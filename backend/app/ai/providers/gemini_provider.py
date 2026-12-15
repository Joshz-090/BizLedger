"""Google Gemini REST API provider adapter using httpx (zero third-party SDK lock-in)."""

from collections.abc import Iterator
import json
import time
from typing import Any
import uuid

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


def _sanitize_schema_for_gemini(schema: dict[str, Any]) -> dict[str, Any]:
    """Strip JSON Schema keys not accepted by Gemini functionDeclarations."""
    cleaned: dict[str, Any] = {}
    for key, val in schema.items():
        if key in {"$schema", "title", "additionalProperties", "default"}:
            continue
        if isinstance(val, dict):
            cleaned[key] = _sanitize_schema_for_gemini(val)
        elif isinstance(val, list):
            cleaned[key] = [
                _sanitize_schema_for_gemini(item) if isinstance(item, dict) else item
                for item in val
            ]
        else:
            cleaned[key] = val
    return cleaned


class GeminiAIProvider(AIProvider):
    """Adapter for Google Gemini generateContent & streamGenerateContent APIs."""

    name = "gemini"
    capabilities = AIProviderCapabilities(
        supports_tool_calling=True,
        supports_streaming=True,
        supports_structured_output=True,
    )

    def __init__(
        self,
        *,
        api_key: str,
        model: str = "gemini-3.5-flash-lite",
        timeout_seconds: float = 25.0,
        max_retries: int = 2,
        base_url: str | None = None,
    ) -> None:
        self.api_key = api_key.strip()
        self.model = model
        self.timeout_seconds = timeout_seconds
        self.max_retries = max(0, max_retries)
        self.base_url = (
            base_url.rstrip("/")
            if base_url
            else "https://generativelanguage.googleapis.com/v1beta"
        )

    def _build_payload(
        self,
        *,
        system_prompt: str,
        messages: list[AIChatMessage],
        tools: list[AIToolSpec],
        max_tokens: int,
        temperature: float,
    ) -> dict[str, Any]:
        contents: list[dict[str, Any]] = []
        for msg in messages:
            if msg.role == "system":
                continue
            if msg.role == "user":
                contents.append({"role": "user", "parts": [{"text": msg.content}]})
            elif msg.role == "assistant":
                parts: list[dict[str, Any]] = []
                if msg.content:
                    parts.append({"text": msg.content})
                for tc in msg.tool_calls:
                    tc_part: dict[str, Any] = {
                        "functionCall": {"name": tc.name, "args": tc.arguments}
                    }
                    if tc.thought_signature:
                        tc_part["thoughtSignature"] = tc.thought_signature
                    parts.append(tc_part)
                if parts:
                    contents.append({"role": "model", "parts": parts})
            elif msg.role == "tool":
                try:
                    parsed = json.loads(msg.content) if msg.content else {}
                except ValueError:
                    parsed = {"result": msg.content}
                if not isinstance(parsed, dict):
                    parsed = {"result": parsed}
                contents.append(
                    {
                        "role": "user",
                        "parts": [
                            {
                                "functionResponse": {
                                    "name": msg.tool_name or "tool",
                                    "response": parsed,
                                }
                            }
                        ],
                    }
                )

        payload: dict[str, Any] = {
            "systemInstruction": {"parts": [{"text": system_prompt}]},
            "contents": contents,
            "generationConfig": {
                "temperature": temperature,
                "maxOutputTokens": max_tokens,
            },
        }
        if tools:
            payload["tools"] = [
                {
                    "functionDeclarations": [
                        {
                            "name": t.name,
                            "description": t.description,
                            "parameters": _sanitize_schema_for_gemini(
                                t.parameters_schema
                            ),
                        }
                        for t in tools
                    ]
                }
            ]
        return payload

    def _parse_response_body(self, data: dict[str, Any]) -> AIProviderResponse:
        candidates = data.get("candidates")
        if not isinstance(candidates, list) or not candidates:
            raise AIProviderMalformedError("Gemini returned no candidates")
        first = candidates[0]
        content_obj = first.get("content") or {}
        parts = content_obj.get("parts") or []
        text_chunks: list[str] = []
        tool_calls: list[AIToolCall] = []
        for part in parts:
            if not isinstance(part, dict):
                continue
            if "text" in part and isinstance(part["text"], str):
                text_chunks.append(part["text"])
            if "functionCall" in part and isinstance(part["functionCall"], dict):
                fc = part["functionCall"]
                name = str(fc.get("name", "")).strip()
                raw_args = fc.get("args") or {}
                if not isinstance(raw_args, dict):
                    raise AIProviderMalformedError("Malformed Gemini tool arguments")
                if name:
                    sig = part.get("thoughtSignature") or part.get("thought_signature")
                    tool_calls.append(
                        AIToolCall(
                            call_id=f"gem_{uuid.uuid4().hex[:12]}",
                            name=name,
                            arguments=raw_args,
                            thought_signature=str(sig) if sig else None,
                        )
                    )

        usage_raw = data.get("usageMetadata") or {}
        usage = AIUsageMetrics(
            prompt_tokens=int(usage_raw.get("promptTokenCount") or 0),
            completion_tokens=int(usage_raw.get("candidatesTokenCount") or 0),
            total_tokens=int(usage_raw.get("totalTokenCount") or 0),
        )
        return AIProviderResponse(
            content="\n".join(text_chunks).strip(),
            provider=self.name,
            model=self.model,
            tool_calls=tuple(tool_calls),
            usage=usage,
            finish_reason=str(first.get("finishReason") or "STOP").lower(),
        )

    def _handle_http_status(self, status_code: int) -> None:
        if status_code in {401, 403}:
            raise AIProviderAuthError()
        if status_code == 429:
            raise AIProviderRateLimitError()
        if status_code >= 500:
            raise AIProviderUnavailableError("Gemini provider temporarily unavailable")
        raise AIProviderMalformedError(
            f"Gemini provider rejected request (HTTP {status_code})"
        )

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
            raise AIProviderAuthError(
                "AI provider key is not configured on the backend"
            )
        url = f"{self.base_url}/models/{self.model}:generateContent"
        payload = self._build_payload(
            system_prompt=system_prompt,
            messages=messages,
            tools=tools,
            max_tokens=max_tokens,
            temperature=temperature,
        )
        headers = {
            "Content-Type": "application/json",
            "x-goog-api-key": self.api_key,
        }

        last_exc: Exception | None = None
        for attempt in range(self.max_retries + 1):
            try:
                with httpx.Client(timeout=self.timeout_seconds) as client:
                    resp = client.post(url, headers=headers, json=payload)
                if resp.status_code in {429, 502, 503, 504} and attempt < self.max_retries:
                    time.sleep(0.4 * (attempt + 1))
                    continue
                if resp.status_code != 200:
                    self._handle_http_status(resp.status_code)
                try:
                    data = resp.json()
                except ValueError as exc:
                    raise AIProviderMalformedError() from exc
                if not isinstance(data, dict):
                    raise AIProviderMalformedError()
                return self._parse_response_body(data)
            except httpx.TimeoutException as exc:
                last_exc = exc
                if attempt < self.max_retries:
                    time.sleep(0.3 * (attempt + 1))
                    continue
                raise AIProviderTimeoutError() from exc
            except httpx.HTTPError as exc:
                last_exc = exc
                if attempt < self.max_retries:
                    time.sleep(0.3 * (attempt + 1))
                    continue
                raise AIProviderUnavailableError(
                    "Unable to reach Gemini AI provider"
                ) from exc
        raise AIProviderUnavailableError() from last_exc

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
            raise AIProviderAuthError(
                "AI provider key is not configured on the backend"
            )
        url = f"{self.base_url}/models/{self.model}:streamGenerateContent?alt=sse"
        payload = self._build_payload(
            system_prompt=system_prompt,
            messages=messages,
            tools=tools,
            max_tokens=max_tokens,
            temperature=temperature,
        )
        headers = {
            "Content-Type": "application/json",
            "x-goog-api-key": self.api_key,
        }
        try:
            with httpx.Client(timeout=self.timeout_seconds) as client:
                with client.stream("POST", url, headers=headers, json=payload) as resp:
                    if resp.status_code != 200:
                        self._handle_http_status(resp.status_code)
                    collected_usage = AIUsageMetrics()
                    collected_tools: list[AIToolCall] = []
                    for line in resp.iter_lines():
                        if not line or not line.startswith("data:"):
                            continue
                        raw_json = line[5:].strip()
                        if not raw_json:
                            continue
                        chunk_data = json.loads(raw_json)
                        parsed = self._parse_response_body(chunk_data)
                        collected_usage = parsed.usage
                        if parsed.tool_calls:
                            collected_tools.extend(parsed.tool_calls)
                        if parsed.content:
                            yield AIStreamChunk(
                                delta_text=parsed.content,
                                is_final=False,
                            )
                    yield AIStreamChunk(
                        delta_text="",
                        is_final=True,
                        usage=collected_usage,
                        tool_calls=tuple(collected_tools),
                    )
        except httpx.TimeoutException as exc:
            raise AIProviderTimeoutError() from exc
        except httpx.HTTPError as exc:
            raise AIProviderUnavailableError() from exc
