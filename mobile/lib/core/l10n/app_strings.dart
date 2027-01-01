import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

enum AppLanguage { en, am }

/// Typed English + Amharic strings for BizLedger (starting with Auth & Errors,
/// extensible to all modules).
class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  bool get isAmharic => language == AppLanguage.am;
  Locale get locale => Locale(language.name);

  String get languageLabel => isAmharic ? 'አማርኛ' : 'English';
  String get switchLanguageShort => isAmharic ? 'EN' : 'አማ';

  // Common & Settings
  String get settings => isAmharic ? 'ቅንብሮች' : 'Settings';
  String get languageSection => isAmharic ? 'ቋንቋ' : 'Language';
  String get languageSubtitle =>
      isAmharic ? 'የመተግበሪያውን ቋንቋ ይምረጡ' : 'Choose app display language';
  String get englishName => 'English';
  String get amharicName => 'አማርኛ';

  // Welcome Screen
  String get welcomeHeadline => isAmharic
      ? 'ንግድዎን በግልጽነት\nያስተዳድሩ።'
      : 'Run your business\nwith clarity.';
  String get welcomeSubtitle => isAmharic
      ? 'ምርቶችን፣ መለኪያዎችን፣ የብር (ETB) ዋጋንና የእቃ ክምችትዎን ለአንድ ወይም ከዚያ በላይ ንግዶች በቀላሉ ይከታተሉ።'
      : 'Track products, units, pricing in ETB, and an auditable stock ledger across one or more businesses.';
  String get featureMultiBizTitle =>
      isAmharic ? 'ለብዙ ንግዶች ዝግጁ' : 'Multi-Business Ready';
  String get featureMultiBizSub => isAmharic
      ? 'የተለያዩ ሱቆችን ወይም መጋዘኖችን በአንድ መለያ ያስተዳድሩ።'
      : 'Manage separate shops or warehouses under one account.';
  String get featureLedgerTitle =>
      isAmharic ? 'በመዝገብ የተደገፈ ክምችት' : 'Ledger-Backed Inventory';
  String get featureLedgerSub => isAmharic
      ? 'እያንዳንዱ የመጀመሪያ ክምችትና ማስተካከያ በሙሉ ታማኝነት ይመዘገባል።'
      : 'Every opening stock and manual adjustment is recorded with full accountability.';
  String get createAccount => isAmharic ? 'መለያ ይፍጠሩ' : 'Create Account';
  String get signIn => isAmharic ? 'ይግቡ' : 'Sign In';

  // Sign In Screen
  String get welcomeBack => isAmharic ? 'እንኳን ደህና መጡ' : 'Welcome back';
  String get signInSubtitle => isAmharic
      ? 'ወደ BizLedger መለያዎ ለመግባት መረጃዎን ያስገቡ።'
      : 'Sign in to access your BizLedger workspace.';
  String get emailAddress => isAmharic ? 'ኢሜይል አድራሻ' : 'Email Address';
  String get password => isAmharic ? 'የይለፍ ቃል' : 'Password';
  String get forgotPassword => isAmharic ? 'የይለፍ ቃል ረሱ?' : 'Forgot password?';
  String get noAccountYet =>
      isAmharic ? 'መለያ የለዎትም?' : "Don't have an account?";
  String get register => isAmharic ? 'ይመዝገቡ' : 'Register';

  // Register Screen
  String get startWithBizLedger =>
      isAmharic ? 'በBizLedger ይጀምሩ' : 'Start with BizLedger';
  String get registerSubtitle => isAmharic
      ? 'የግል መለያዎን ይፍጠሩ፣ ከዚያም ንግድዎን ይመዝግቡ።'
      : 'Create your personal account, then register your business.';
  String get fullName => isAmharic ? 'ሙሉ ስም' : 'Full Name';
  String get fullNameFieldLabel => isAmharic ? 'ሙሉ ስም' : 'Full name';
  String get phoneOptional =>
      isAmharic ? 'ስልክ ቁጥር (አማራጭ)' : 'Phone Number (optional)';
  String get confirmPassword =>
      isAmharic ? 'የይለፍ ቃል ያረጋግጡ' : 'Confirm Password';
  String get alreadyRegistered =>
      isAmharic ? 'ቀድመው ተመዝግበዋል?' : 'Already registered?';
  String get accountCreatedConfirmEmail => isAmharic
      ? 'መለያዎ ተፈጥሯል። መጀመሪያ ኢሜይልዎ ውስጥ የተላከውን የማረጋገጫ ሊንክ ይንኩና ከዚያ ይግቡ።'
      : 'Account created. Check your email to confirm, then sign in.';

  // Forgot Password Screen
  String get passwordRecovery =>
      isAmharic ? 'የይለፍ ቃል ማስመለሻ' : 'Password Recovery';
  String get resetYourPassword =>
      isAmharic ? 'የይለፍ ቃልዎን ይቀይሩ' : 'Reset your password';
  String get resetPasswordPrompt => isAmharic
      ? 'ከBizLedger መለያዎ ጋር የተገናኘውን ኢሜይል አድራሻ ያስገቡ።'
      : 'Enter the email address associated with your BizLedger account.';
  String get sendRecoveryEmail =>
      isAmharic ? 'የማስመለሻ ኢሜይል ላክ' : 'Send Recovery Email';
  String get resetLinkSent =>
      isAmharic ? 'የመቀየሪያ ሊንክ ተልኳል' : 'Reset Link Sent';
  String resetLinkSentBody(String email) => isAmharic
      ? 'በ $email መለያ ካለ፣ የይለፍ ቃል መቀየሪያ መመሪያ በቅርቡ ይደርስዎታል።'
      : 'If an account exists for $email, you will receive password recovery instructions shortly.';
  String get backToSignIn => isAmharic ? 'ወደ መግቢያ ተመለስ' : 'Back to Sign In';

  // Form Validation Messages
  String fieldRequired(String label) =>
      isAmharic ? '$label ያስፈልጋል' : '$label is required';
  String fieldMinLength(String label, int min) => isAmharic
      ? '$label ቢያንስ $min ፊደላት መሆን አለበት'
      : '$label must be at least $min characters';
  String get emailRequired =>
      isAmharic ? 'ኢሜይል አድራሻ ያስፈልጋል' : 'Email is required';
  String get emailInvalid =>
      isAmharic ? 'እባክዎ ትክክለኛ ኢሜይል ያስገቡ' : 'Enter a valid email address';
  String get passwordRequired =>
      isAmharic ? 'የይለፍ ቃል ያስፈልጋል' : 'Password is required';
  String get passwordMin8 => isAmharic
      ? 'የይለፍ ቃሉ ቢያንስ 8 ፊደላት ወይም ቁጥሮች መሆን አለበት'
      : 'Password must be at least 8 characters';
  String get passwordsDoNotMatch =>
      isAmharic ? 'የይለፍ ቃሎቹ አይመሳሰሉም' : 'Passwords do not match';

  // Human-Friendly Error Messages (Never Developer Jargon)
  String get errNoInternet => isAmharic
      ? 'የኢንተርኔት ግንኙነት የለም። እባክዎ ዋይፋይ (Wi-Fi) ወይም የሞባይል ዳታ አብርተው እንደገና ይሞክሩ።'
      : 'No internet connection. Please turn on Wi-Fi or mobile data and try again.';
  String get errServerUnavailable => isAmharic
      ? 'የBizLedger ሰርቨር አልተነሳም ወይም ምላሽ እየሰጠ አይደለም። እባክዎ ጥቂት ሰከንዶች ጠብቀው እንደገና ይሞክሩ።'
      : 'The BizLedger server is starting up or not responding right now. Please wait a moment and try again.';
  String get errInvalidCredentials => isAmharic
      ? 'ያስገቡት ኢሜይል ወይም የይለፍ ቃል ትክክል አይደለም። እባክዎ አረጋግጠው እንደገና ይሞክሩ።'
      : 'Incorrect email or password. Please check your details and try again.';
  String get errEmailNotConfirmed => isAmharic
      ? 'ኢሜይልዎ ገና አልተረጋገጠም። ከመግባትዎ በፊት ወደ ኢሜይልዎ የተላከውን የማረጋገጫ ሊንክ ይክፈቱ።'
      : 'Your email is not confirmed yet. Please open the confirmation link sent to your email before signing in.';
  String get errEmailAlreadyRegistered => isAmharic
      ? 'በዚህ ኢሜይል የተመዘገበ መለያ አለ። መግባት ይሞክሩ ወይም "የይለፍ ቃል ረሱ?" የሚለውን ይጠቀሙ።'
      : 'An account with this email already exists. Please sign in or use "Forgot password?".';
  String get errWeakPassword => isAmharic
      ? 'የይለፍ ቃሉ በጣም ቀላል ነው። እባክዎ ቢያንስ 8 ፊደላትና ቁጥሮች ያሉት ጠንካራ የይለፍ ቃል ይምረጡ።'
      : 'Please choose a stronger password (at least 8 characters).';
  String get errInvalidEmailFormat => isAmharic
      ? 'እባክዎ ትክክለኛ የኢሜይል አድራሻ ያስገቡ (ለምሳሌ፡ name@example.com)።'
      : 'Please enter a valid email address (for example: name@example.com).';
  String get errRateLimited => isAmharic
      ? 'በጣም ብዙ ጊዜ ሞክረዋል። እባክዎ አንድ ደቂቃ ጠብቀው እንደገና ይሞክሩ።'
      : 'Too many attempts. Please wait a minute and try again.';
  String get errSessionExpired => isAmharic
      ? 'የመግቢያ ጊዜዎ አልቋል። እባክዎ እንደገና ይግቡ።'
      : 'Your session has expired. Please sign in again.';
  String get errServiceNotReady => isAmharic
      ? 'መተግበሪያው ከሰርቨር ጋር አልተገናኘም። እባክዎ ትክክለኛውን መተግበሪያ መጫንዎን ያረጋግጡ።'
      : 'The app is missing server configuration. Please reinstall the official app or contact support.';
  String get errServerInternal => isAmharic
      ? 'በሰርቨሩ ላይ ጊዜያዊ ችግር ተፈጥሯል። እባክዎ ትንሽ ቆይተው እንደገና ይሞክሩ።'
      : 'Something went wrong on our server. Please try again in a moment.';
  String get errGenericFriendly => isAmharic
      ? 'ችግር ተፈጥሯል። እባክዎ ግንኙነትዎን አረጋግጠው እንደገና ይሞክሩ።'
      : 'Something went wrong. Please check your details and connection, then try again.';
  String get errInvalidInviteToken => isAmharic
      ? 'የግብዣ ኮዱ ትክክል አይደለም ወይም ጊዜው አልፏል። እባክዎ ትክክለኛውን ኮድ አረጋግጠው እንደገና ይሞክሩ።'
      : 'Invalid or expired invite token. Please check the token and try again.';
  String get errInviteExpired => isAmharic
      ? 'የዚህ ግብዣ ጊዜ አልፏል። የንግዱ ባለቤት አዲስ ግብዣ እንዲልክልዎ ይጠይቁ።'
      : 'This invitation has expired. Ask the business owner for a new invite.';
  String get errInviteWrongEmail => isAmharic
      ? 'ይህ ግብዣ የተላከው ለሌላ ኢሜይል አድራሻ ነው። በተጋበዙበት ኢሜይል ይግቡ።'
      : 'This invitation was issued to a different email address. Sign in with the invited email.';
  String get errInviteAlreadyMember => isAmharic
      ? 'እርስዎ ቀድሞውኑ የዚህ ንግድ ንቁ አባል ነዎት።'
      : 'You are already an active member of this business.';

  // Generic state views & parameterized labels
  String get somethingWentWrongTitle =>
      isAmharic ? 'ችግር ተፈጥሯል' : 'Something went wrong';
  String get tryAgain => isAmharic ? 'እንደገና ሞክር' : 'Try Again';

  String archivedSubtitle(int count) =>
      isAmharic ? '$count የተቀመጡ' : '$count archived';
  String receivableSubtitle(String formatted) =>
      isAmharic ? 'የሚቀበል: $formatted' : 'Receivable: $formatted';
  String payableSubtitle(String formatted) =>
      isAmharic ? 'የሚከፈል: $formatted' : 'Payable: $formatted';
  String expensesSubtitle(String formatted) =>
      isAmharic ? 'ወጪዎች: $formatted' : 'Expenses: $formatted';
  String marginSubtitle(Decimal pct) => isAmharic
      ? 'ትርፍ ${pct.toStringAsFixed(1)}%'
      : 'Margin ${pct.toStringAsFixed(1)}%';
  String roleSubtitle(String roleCode) =>
      isAmharic ? 'ሚና: $roleCode' : 'Role: $roleCode';

  /// Translates UI strings across all modules when Amharic is selected;
  /// returns English cleanly as the default.
  String tr(String english) {
    if (!isAmharic) return english;
    return _amMap[english] ?? english;
  }

  static const Map<String, String> _amMap = {
    // Navigation & Core
    'Dashboard': 'ዳሽቦርድ',
    'Sales': 'ሽያጭ',
    'Purchases': 'ግዢ',
    'Products': 'ምርቶች',
    'Settings': 'ቅንብሮች',
    'Loading...': 'በመጫን ላይ...',
    'Loading business overview...': 'የንግድ መረጃ በመጫን ላይ...',
    'Loading products...': 'ምርቶችን በመጫን ላይ...',
    'Loading inventory...': 'ክምችትን በመጫን ላይ...',
    'Loading candidates...': 'መልዕክቶችን በመጫን ላይ...',
    'Try Again': 'እንደገና ሞክር',
    'Cancel': 'ሰርዝ',
    'Save': 'አስቀምጥ',
    'Create': 'ፍጠር',
    'Update': 'አዘምን',
    'Delete': 'ሰርዝ',
    'Confirm': 'አረጋግጥ',
    'Close': 'ዝጋ',
    'Edit': 'አስተካክል',
    'Search': 'ፈልግ',
    'Filter': 'አጣራ',
    'All': 'ሁሉም',
    'Archived': 'የተቀመጠ',
    'Active': 'ንቁ',
    'Inactive': 'የቦዘነ',
    'Pending': 'በመጠባበቅ ላይ',
    'Confirmed': 'የተረጋገጠ',
    'Rejected': 'ውድቅ የተደረገ',
    'Duplicates': 'ተደጋጋሚዎች',
    'In Stock': 'ክምችት አለ',
    'Low Stock': 'ዝቅተኛ ክምችት',
    'Out of Stock': 'ከክምችት ያለቀ',

    // Dashboard
    'No business selected': 'ምንም ንግድ አልተመረጠም',
    'Select or create a business to view your dashboard.':
        'ዳሽቦርድዎን ለማየት ንግድ ይምረጡ ወይም አዲስ ይፍጠሩ።',
    'Select Business': 'ንግድ ይምረጡ',
    'Notifications': 'ማሳወቂያዎች',
    'AI Business Assistant': 'የAI ንግድ ረዳት',
    'Categories': 'ምድቦች',
    'Active Products': 'ንቁ ምርቶች',
    'Active catalog groups': 'ንቁ የምድብ ቡድኖች',
    'Total Stock Units': 'ጠቅላላ የክምችት ብዛት',
    'Combined unit count': 'ጠቅላላ የእቃ ቁጥር',
    'Low-Stock Items': 'ዝቅተኛ ክምችት ያላቸው',
    'At or below threshold': 'ከዝቅተኛው ወሰን በታች',
    'All levels healthy': 'ሁሉም ክምችት ደህና ነው',
    'Out-of-Stock': 'ከክምችት ያለቀ',
    'Zero available stock': 'ዜሮ ክምችት የቀረ',
    'No stockouts': 'ያለቀ ምርት የለም',
    'Stock Cost Value': 'የክምችት ግዢ ዋጋ',
    'At purchase cost': 'በግዢ ዋጋ የተሰላ',
    'Sales Revenue': 'የሽያጭ ገቢ',
    'Purchases Value': 'የግዢ መጠን',
    'Cash & Bank': 'ጥሬ ገንዘብና ባንክ',
    'Net Profit (Month)': 'የወሩ የተጣራ ትርፍ',
    'Tap for reports': 'ሪፖርቶችን ለማየት ይንኩ',
    'Telebirr + Bank (SMS)': 'ቴሌብር + ባንክ (SMS)',
    'Tap to enable SMS sync': 'SMS ማመሳሰልን ለማብራት ይንኩ',
    'Quick Actions': 'ፈጣን ተግባራት',
    'New Sale': 'አዲስ ሽያጭ',
    'New Purchase': 'አዲስ ግዢ',
    'Customers': 'ደንበኞች',
    'Suppliers': 'አቅራቢዎች',
    'Add Product': 'ምርት ጨምር',
    'Adjust Stock': 'ክምችት አስተካክል',
    'Inventory': 'ክምችት',
    'All Products': 'ሁሉም ምርቶች',
    'Team & Roles': 'ቡድን እና ሚናዎች',
    'Finance Hub': 'የፋይናንስ ማዕከል',
    'Reports & P&L': 'ሪፖርቶች እና ትርፍ/ኪሳራ',
    'AI Assistant': 'AI ረዳት',
    'SMS Intel': 'SMS መረጃ',
    'Integrations': 'ውህደቶች',
    'Offline Sync': 'ያለ ኢንተርኔት ማመሳሰል',
    'Recent Inventory Movements': 'የቅርብ ጊዜ የክምችት እንቅስቃሴዎች',
    'View Ledger': 'መዝገብ ይመልከቱ',
    'No inventory movements recorded yet': 'እስካሁን ምንም የክምችት እንቅስቃሴ አልተመዘገበም',
    'Add a product with opening stock or record a manual stock adjustment.':
        'ምርት ከመነሻ ክምችት ጋር ይጨምሩ ወይም የክምችት ማስተካከያ ይመዝግቡ።',

    // Settings & Businesses
    'Active Business': 'ንቁ ንግድ',
    'Switch': 'ቀይር',
    'Edit Business Details': 'የንግድ መረጃ አስተካክል',
    'Allow Negative Stock': 'ከዜሮ በታች ክምችት ፍቀድ',
    'Permit stock adjustments below zero when explicitly required':
        'አስፈላጊ ሲሆን ከዜሮ በታች የክምችት ማስተካከያ ይፍቀድ',
    'Negative stock policy enabled': 'ከዜሮ በታች ክምችት ተፈቅዷል',
    'Negative stock policy disabled': 'ከዜሮ በታች ክምችት ተከልክሏል',
    'Manage members, invitations, and audit logs':
        'አባላትን፣ ግብዣዎችን እና የኦዲት መዝገቦችን ያስተዳድሩ',
    'Inventory Ledger': 'የክምችት መዝገብ',
    'Financial Management': 'የፋይናንስ አስተዳደር',
    'Reports & Analytics': 'ሪፖርቶች እና ትንታኔ',
    'SMS Transaction Intelligence': 'የSMS ግብይት መረጃ',
    'Smart Integrations & CSV': 'ዘመናዊ ውህደቶች እና CSV',
    'Notifications & Alert Rules': 'ማሳወቂያዎች እና ማስጠንቀቂያዎች',
    'Offline & Sync Center': 'ያለ ኢንተርኔት ማመሳሰያ ማዕከል',
    'Select or Create Business': 'ንግድ ይምረጡ ወይም ይፍጠሩ',
    'My Business Invitations': 'የንግድ ግብዣዎቼ',
    'Appearance': 'ገጽታ',
    'Theme Mode': 'የቀለም ገጽታ',
    'System': 'ስርዓት',
    'Light': 'ብርሃን',
    'Dark': 'ጨለማ',
    'Sign Out': 'ውጣ',
    'Your Businesses': 'የእርስዎ ንግዶች',
    'Create New Business': 'አዲስ ንግድ ፍጠር',
    'Create Business': 'ንግድ ፍጠር',
    'Business Name': 'የንግድ ስም',
    'Business Type': 'የንግድ ዓይነት',
    'Default Currency': 'ነባሪ ገንዘብ',
    'Country': 'ሀገር',
    'City': 'ከተማ',
    'Address': 'አድራሻ',
    'Profile': 'መገለጫ',

    // Products, Inventory, Customers, Suppliers
    'Products & Catalog': 'ምርቶች እና ዝርዝር',
    'Product Details': 'የምርት ዝርዝር',
    'New Product': 'አዲስ ምርት',
    'Edit Product': 'ምርት አስተካክል',
    'Product Categories': 'የምርት ምድቦች',
    'Stock Adjustment': 'የክምችት ማስተካከያ',
    'Adjust Inventory': 'ክምችት አስተካክል',
    'Opening Stock': 'መነሻ ክምችት',
    'Purchase Cost': 'የግዢ ዋጋ',
    'Selling Price': 'የሽያጭ ዋጋ',
    'Minimum Stock Level': 'ዝቅተኛ የክምችት መጠን',
    'Customer Details': 'የደንበኛ ዝርዝር',
    'New Customer': 'አዲስ ደንበኛ',
    'Supplier Details': 'የአቅራቢ ዝርዝር',
    'New Supplier': 'አዲስ አቅራቢ',

    // Sales & Purchases
    'Sales & Invoices': 'ሽያጭ እና ደረሰኞች',
    'Sales History': 'የሽያጭ ታሪክ',
    'Create Sale': 'ሽያጭ ፍጠር',
    'Sale Details': 'የሽያጭ ዝርዝር',
    'Sale Invoice': 'የሽያጭ ደረሰኝ',
    'Purchases & Bills': 'ግዢዎች እና ደረሰኞች',
    'Purchase History': 'የግዢ ታሪክ',
    'Create Purchase': 'ግዢ ፍጠር',
    'Purchase Details': 'የግዢ ዝርዝር',
    'Record Payment': 'ክፍያ መዝግብ',

    // Finance & Analytics
    'Income': 'ገቢ',
    'Expenses': 'ወጪዎች',
    'Accounts': 'ሂሳቦች',
    'Chart of Accounts': 'የሂሳብ መደቦች',
    'Profit & Loss': 'ትርፍ እና ኪሳራ',
    'Cash Flow': 'የገንዘብ ፍሰት',
    'Receivables': 'የሚቀበሉ እዳዎች',
    'Payables': 'የሚከፈሉ እዳዎች',

    // AI, SMS & Offline
    'AI Action Proposals': 'የAI የተግባር ሀሳቦች',
    'AI Settings': 'የAI ቅንብሮች',
    'Balances & Review': 'ቀሪ ሂሳብ እና ግምገማ',
    'Auto-Sync & Banks': 'ራስ-ሰር ማመሳሰል እና ባንኮች',
    'Combined Business Balance (SMS)': 'ጠቅላላ የንግድ ቀሪ ሂሳብ (SMS)',
    'Automatic Background SMS Reader': 'ራስ-ሰር የSMS አንባቢ',
    'Select Business Banks & Wallets to Read': 'የሚነበቡ ባንኮችንና ዋሌቶችን ይምረጡ',
    'Save Banks & Sync': 'ባንኮችን አስቀምጥና አመሳስል',
    'Enable Telebirr & CBE Auto-Read': 'ቴሌብር እና CBE ራስ-ሰር ንባብ አብራ',
    'Smart Integrations': 'ዘመናዊ ውህደቶች',
    'Sync Now': 'አሁን አመሳስል',

    // Additional Business, Catalog, Sales & Purchases phrases
    'Invitations': 'ግብዣዎች',
    'Loading your businesses...': 'ንግዶችዎ በመጫን ላይ...',
    'No business registered yet': 'እስካሁን የተመዘገበ ንግድ የለም',
    'Create your first business to manage categories, products, and inventory.':
        'ምድቦችን፣ ምርቶችን እና ክምችትን ለማስተዳደር የመጀመሪያ ንግድዎን ይፍጠሩ።',
    'Add Another Business': 'ሌላ ንግድ ጨምር',
    'Search by name, SKU, or barcode...': 'በስም፣ በSKU ወይም በባርኮድ ይፈልጉ...',
    'Loading sales summary...': 'የሽያጭ ማጠቃለያ በመጫን ላይ...',
    'Total Sales Revenue': 'ጠቅላላ የሽያጭ ገቢ',
    'Collected Payments': 'የተሰበሰቡ ክፍያዎች',
    'Customer Receivables': 'የደንበኞች እዳ',
    'Unpaid / partial balances': 'ያልተከፈሉ / በከፊል የተከፈሉ ቀሪዎች',
    'All Sales': 'ሁሉም ሽያጮች',
    'Recent Sales': 'የቅርብ ጊዜ ሽያጮች',
    'See All': 'ሁሉንም ይመልከቱ',
    'Loading purchases summary...': 'የግዢ ማጠቃለያ በመጫን ላይ...',
    'Purchased Inventory': 'የተገዛ ክምችት',
    'Paid to Suppliers': 'ለአቅራቢዎች የተከፈለ',
    'Supplier Payables': 'ለአቅራቢ የሚከፈል እዳ',
    'Outstanding balances': 'ቀሪ እዳዎች',
    'Record Purchase': 'ግዢ መዝግብ',
    'All Purchases': 'ሁሉም ግዢዎች',
    'Recent Purchases': 'የቅርብ ጊዜ ግዢዎች',

    // Finance, Analytics, AI, SMS, Notifications & Offline
    'Business Analytics': 'የንግድ ትንታኔ',
    'Loading financial summary...': 'የፋይናንስ ማጠቃለያ በመጫን ላይ...',
    'Cash & Bank Total': 'ጥሬ ገንዘብ እና ባንክ ጠቅላላ',
    'Receivables (AR)': 'የሚቀበል እዳ (AR)',
    'Customers owe you': 'ደንበኞች የሚከፍሉት እዳ',
    'Payables (AP)': 'የሚከፈል እዳ (AP)',
    'Owed to suppliers': 'ለአቅራቢዎች የሚከፈል',
    'Operating Expenses': 'የሥራ ማስኬጃ ወጪዎች',
    'Other Income': 'ሌላ ገቢ',
    'Non-sale revenue': 'ከሽያጭ ውጪ ገቢ',
    'Bank & Mobile': 'ባንክ እና ሞባይል ገንዘብ',
    'Modules': 'ክፍሎች',
    'Cash, Bank & Transfers': 'ጥሬ ገንዘብ፣ ባንክ እና ዝውውሮች',
    'Debt Aging & Statements': 'የእዳ ጊዜ እና መግለጫዎች',
    'Accounting & Double-Entry': 'ሂሳብ አያያዝ (Double-Entry)',
    'P&L, Cash Flow & Reports': 'ትርፍ/ኪሳራ፣ የገንዘብ ፍሰት እና ሪፖርቶች',
    'Calculating business KPIs...': 'የንግድ አመላካቾች በመሰላት ላይ...',
    'Net Sales Revenue': 'የተጣራ የሽያጭ ገቢ',
    'Net Profit': 'የተጣራ ትርፍ',
    'Liquid Cash & Bank': 'ጥሬ ገንዘብ እና ባንክ',
    'Inventory Value (WAC)': 'የክምችት ዋጋ',
    'Receivables / Payables': 'ተቀባይ / ተከፋይ እዳዎች',
    'Detailed Reports': 'ዝርዝር ሪፖርቶች',
    'Today': 'ዛሬ',
    'Yesterday': 'ትላንት',
    'This Week': 'በዚህ ሳምንት',
    'Last Week': 'ባለፈው ሳምንት',
    'This Month': 'በዚህ ወር',
    'Last Month': 'ባለፈው ወር',
    'This Year': 'በዚህ ዓመት',
    'Custom': 'የተመረጠ ቀን',
    'Action Proposals': 'የተግባር ሀሳቦች',
    'AI Usage & Settings': 'የAI አጠቃቀም እና ቅንብሮች',
    'New Chat': 'አዲስ ውይይት',
    'Notifications & Alerts': 'ማሳወቂያዎች እና ማስጠንቀቂያዎች',
    'Alerts': 'ማስጠንቀቂያዎች',
    'Preferences': 'ምርጫዎች',
    'New Offline Sale': 'አዲስ ያለ ኢንተርኔት ሽያጭ',
    'Sync Catalog Snapshot': 'የእቃ ዝርዝር አመሳስል',

    // Invitations
    'Pending Invitations': 'በመጠባበቅ ላይ ያሉ ግብዣዎች',
    'Checking invitations...': 'ግብዣዎችን በመፈለግ ላይ...',
    'No pending invitations': 'በመጠባበቅ ላይ ያለ ግብዣ የለም',
    'Invitations sent to your verified email will appear here, or you can enter an invite token.':
        'ወደ ተረጋገጠው ኢሜይልዎ የተላኩ ግብዣዎች እዚህ ይታያሉ፣ ወይም የግብዣ ኮድ ማስገባት ይችላሉ።',
    'Enter Invite Token': 'የግብዣ ኮድ ያስገቡ',
    'Accept via Invite Token': 'በግብዣ ኮድ ይቀበሉ',
    'Invite Token': 'የግብዣ ኮድ',
    'Paste the token shared by the business owner':
        'የንግዱ ባለቤት የላከልዎትን ኮድ እዚህ ያስገቡ',
    'Accept': 'ተቀበል',
    'Accept Invitation': 'ግብዣውን ተቀበል',
    'Invitation accepted': 'ግብዣው ተቀብሏል',
    'Please enter an invite token.': 'እባክዎ የግብዣ ኮድ ያስገቡ።',
    'Invite token must be at least 8 characters.':
        'የግብዣ ኮዱ ቢያንስ 8 ፊደላት ወይም ቁጥሮች መሆን አለበት።',

    // Guest partners & product units
    'Guest (Walk-in Customer)': 'እንግዳ ደንበኛ (ነባሪ)',
    'Guest (One-time Supplier)': 'እንግዳ አቅራቢ (ነባሪ)',
    'Guest Supplier': 'እንግዳ አቅራቢ',
    'Guest (Walk-in)': 'እንግዳ ደንበኛ',
    'Number only': 'ቁጥር ብቻ',
    'Unitless': 'መለኪያ የሌለው',
    'Product Photo (optional)': 'የምርት ፎቶ (አማራጭ)',
    'Choose from Storage': 'ከስልክ ማህደር ይምረጡ',
    'Take Photo': 'ፎቶ አንሳ',
    'Remove': 'አስወግድ',
    'Could not load image from storage.': 'ምስሉን ከማህደር መጫን አልተቻለም።',
  };
}
