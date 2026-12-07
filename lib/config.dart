// MF Cloud backend connection (only used for SMS credit + sending —
// student data stays on the phone). The key below is the public
// publishable key, safe to embed in the app.
const String sbUrl = 'https://zikewdwmqqvsoatkhzvy.supabase.co';
const String sbKey = 'sb_publishable_rsGbNpdoxUZgp6xcIsyqiQ_pAA3SGJP';

/// bKash number where users send money to recharge SMS credit.
/// TODO(owner): replace with the REAL bKash number before release —
/// this placeholder is shown in the app's Settings recharge card.
const String bkashNumber = '01336937892';

/// Price of one SMS in taka. Credit counts are always shown rounded.
const double smsRateTaka = 0.45;
