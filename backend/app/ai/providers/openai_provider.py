"""OpenAI and OpenAI-compatible Chat Completions REST adapter."""

from collections.abc import Iterator
import json
import time
from typing import Any

import httpx

from app.ai.providers.base import (
    AIChatMessage,
    AIProvider,
    AIProviderAuthError,
    AIProviderCapabilities,
    AIProviderMalformedError,
    AIProviderRateLimitError,
    AIProviderResponse,
    AIProviderTimeoutError,
    AIProviderUnavailableError,
    AIStreamChunk,
    AIToolCall,
    AIToolSpec,
    AIUsageMetrics,
)


class OpenAICompatibleProvider(AIProvider):
    """Adapter for OpenAI /chat/completions and compatible inference endpoints."""

    name = "openai"
    capabilities = AIProviderCapabilities(
        supports_tool_calling=True,
        supports_streaming=True,
        supports_structured_output=True,
    )

    def __init__(
        self,
        *,
        api_key: str,
        model: str = "gpt-4o-mini",
        timeout_seconds: float = 25.0,
        max_retries: int = 2,
        base_url: str | None = None,
    ) -> None:
        self.api_key = api_key.strip()
        self.model = model
        self.timeout_seconds = timeout_seconds
        self.max_retries = max(0, max_retries)
        self.base_url = (
            base_url.rstrip("/") if base_url else "https://api.openai.com/v1"
        )

    def _build_payload(
        self,
        *,
        system_prompt: str,
        messages: list[AIChatMessage],
        tools: list[AIToolSpec],
        max_tokens: int,
        temperature: float,
        stream: bool = False,
    ) -> dict[str, Any]:
        wire_msgs: list[dict[str, Any]] = [{"role": "system", "content": system_prompt}]
        for msg in messages:
            if msg.role == "system":
                continue
            if msg.role == "tool":
                wire_msgs.append(
                    {
                        "role": "tool",
                        "tool_call_id": msg.tool_call_id or "call_0",
                        "content": msg.content,
                    }
                )
            elif msg.role == "assistant" and msg.tool_calls:
                wire_msgs.append(
                    {
                        "role": "assistant",
                        "content": msg.content or None,
                        "tool_calls": [
                            {
                                "id": tc.call_id,
                                "type": "function",
                                "function": {
                                    "name": tc.name,
                                    "arguments": json.dumps(tc.arguments),
                                },
                            }
                            for tc in msg.tool_calls
                        ],
                    }
                )
            else:
                wire_msgs.append({"role": msg.role, "content": msg.content})

        payload: dict[str, Any] = {
            "model": self.model,
            "messages": wire_msgs,
            "max_tokens": max_tokens,
            "temperature": temperature,
            "stream": stream,
        }
        if tools:
            payload["tools"] = [
                {
                    "type": "function",
                    "function": {
                        "name": t.name,
                        "description": t.description,
                        "parameters": t.parameters_schema,
                    },
                }
                for t in tools
            ]
        return payload

    def _handle_status(self, code: int) -> None:
        if code in {401, 403}:
            raise AIProviderAuthError()
        if code == 429:
            raise AIProviderRateLimitError()
        if code >= 500:
            raise AIProviderUnavailableError("OpenAI-compatible provider unavailable")
        raise AIProviderMalformedError(f"Provider rejected request (HTTP {code})")

    def generate(
        self,
        *,
        system_prompt: str,
        messages: list[AIChatMessage],
        tools: list[AIToolSpec],
        max_tokens: int,
        temperature: float,
    ) -> AIProviderResponse:
        if not self.api_key:
            raise AIProviderAuthError("AI API key is not configured on backend")
        url = f"{self.base_url}/chat/completions"
        payload = self._build_payload(
            system_prompt=system_prompt,
            messages=messages,
            tools=tools,
            max_tokens=max_tokens,
            temperature=temperature,
            stream=False,
        )
        headers = {
            "Content-Type": "application/json",
            "Authorization": f"Bearer {self.api_key}",
        }

        for attempt in range(self.max_retries + 1):
            try:
                with httpx.Client(timeout=self.timeout_seconds) as client:
                    resp = client.post(url, headers=headers, json=payload)
                if resp.status_code in {429, 502, 503, 504} and attempt < self.max_retries:
                    time.sleep(0.4 * (attempt + 1))
                    continue
                if resp.status_code != 200:
                    self._handle_status(resp.status_code)
                data = resp.json()
                choices = data.get("choices")
                if not isinstance(choices, list) or not choices:
                    raise AIProviderMalformedError("No completion choices returned")
                msg_obj = choices[0].get("message") or {}
                raw_calls = msg_obj.get("tool_calls") or []
                parsed_calls: list[AIToolCall] = []
                for idx, tc in enumerate(raw_calls):
                    fn = tc.get("function") or {}
                    arg_text = fn.get("arguments") or "{}"
                    try:
                        parsed_args = (
                            json.loads(arg_text)
                            if isinstance(arg_text, str)
                            else arg_text
                        )
                    except ValueError as exc:
                        raise AIProviderMalformedError(
                            "Invalid JSON tool arguments from model"
                        ) from exc
                    if not isinstance(parsed_args, dict):
                        raise AIProviderMalformedError()
                    parsed_calls.append(
                        AIToolCall(
                            call_id=str(tc.get("id") or f"call_{idx}"),
                            name=str(fn.get("name") or ""),
                            arguments=parsed_args,
                        )
                    )
                usage_raw = data.get("usage") or {}
                usage = AIUsageMetrics(
                    prompt_tokens=int(usage_raw.get("prompt_tokens") or 0),
                    completion_tokens=int(usage_raw.get("completion_tokens") or 0),
                    total_tokens=int(usage_raw.get("total_tokens") or 0),
                )
                return AIProviderResponse(
                    content=str(msg_obj.get("content") or "").strip(),
                    provider=self.name,
                    model=self.model,
                    tool_calls=tuple(parsed_calls),
                    usage=usage,
                    finish_reason=str(choices[0].get("finish_reason") or "stop"),
                )
            except httpx.TimeoutException as exc:
                if attempt < self.max_retries:
                    time.sleep(0.3 * (attempt + 1))
                    continue
                raise AIProviderTimeoutError() from exc
            except httpx.HTTPError as exc:
                if attempt < self.max_retries:
                    time.sleep(0.3 * (attempt + 1))
                    continue
                raise AIProviderUnavailableError() from exc
        raise AIProviderUnavailableError()

    def stream(
        self,
        *,
        system_prompt: str,
        messages: list[AIChatMessage],
        tools: list[AIToolSpec],
        max_tokens: int,
        temperature: float,
    ) -> Iterator[AIStreamChunk]:
        if not self.api_key:
            raise AIProviderAuthError("AI API key is not configured on backend")
        url = f"{self.base_url}/chat/completions"
        payload = self._build_payload(
            system_prompt=system_prompt,
            messages=messages,
            tools=tools,
            max_tokens=max_tokens,
            temperature=temperature,
            stream=True,
        )
        headers = {
            "Content-Type": "application/json",
            "Authorization": f"Bearer {self.api_key}",
        }
        try:
            with httpx.Client(timeout=self.timeout_seconds) as client:
                with client.stream("POST", url, headers=headers, json=payload) as resp:
                    if resp.status_code != 200:
                        self._handle_status(resp.status_code)
                    for line in resp.iter_lines():
                        if not line or not line.startswith("data:"):
                            continue
                        raw = line[5:].strip()
                        if raw == "[DONE]":
                            yield AIStreamChunk(delta_text="", is_final=True)
                            return
                        chunk = json.loads(raw)
                        choices = chunk.get("choices") or []
                        if choices:
                            delta = (choices[0].get("delta") or {}).get("content")
                            if isinstance(delta, str) and delta:
                                yield AIStreamChunk(delta_text=delta, is_final=False)
                    yield AIStreamChunk(delta_text="", is_final=True)
        except httpx.TimeoutException as exc:
            raise AIProviderTimeoutError() from exc
        except httpx.HTTPError as exc:
            raise AIProviderUnavailableError() from exc
