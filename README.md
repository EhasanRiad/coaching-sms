# কোচিং খাতা SMS — Flutter অ্যাপ

স্ক্রিনশটের ডিজাইন অনুযায়ী বানানো অফলাইন-ফার্স্ট Android অ্যাপ: ড্যাশবোর্ড, ছাত্র, হাজিরা, SMS, আরও — ৫ ট্যাব, বাংলা UI, বাংলা সংখ্যা।

## কীভাবে বিল্ড করবেন (GitHub Actions)

1. এই ফোল্ডারের সব ফাইল একটা নতুন GitHub রিপোতে push করুন (ফোল্ডারের ভেতরের ফাইলগুলো রিপোর রুটে থাকবে: `pubspec.yaml`, `lib/`, `.github/`, `supabase/`)
2. রিপোর **Actions** ট্যাবে যান → `Build APK (debug)` workflow নিজে থেকেই চলবে (push হলেই)। ম্যানুয়ালি চালাতে: Actions → Build APK (debug) → **Run workflow**
3. বিল্ড শেষ হলে ওই রানের নিচে **Artifacts** থেকে `coaching-sms-debug-apk` ডাউনলোড করুন
4. ফোনে APK-টা ইনস্টল করুন (প্রথমবার "unknown source" অনুমতি লাগতে পারে)

> এই প্রজেক্টে `android/` ফোল্ডার রাখা হয়নি — Actions-এর ভেতর `flutter create` দিয়ে scaffold বানিয়ে শুধু `android/` কপি করা হয়, তারপর `flutter build apk --debug` চলে। আপনার `lib/` আর `pubspec.yaml` অপরিবর্তিত থাকে।

## আর্কিটেকচার

| অংশ | কোথায় থাকে |
|---|---|
| ছাত্র, ব্যাচ, হাজিরা, SMS লগ | **শুধু ফোনে** — SQLite (sqflite), কোনো সার্ভার কপি নেই |
| প্রতিষ্ঠানের নাম, সেন্ডার আইডি, টেমপ্লেট, ক্যাশ করা ব্যালেন্স | ফোনে — SharedPreferences |
| SMS ক্রেডিট ব্যালেন্স | **অনলাইন** — Supabase `sms_wallet` (শুধু পড়া হয়) |
| SMS পাঠানো | **অনলাইন** — Supabase Edge Function `send-sms` → Automas API |

- প্রথমবার অ্যাপ খুললে ডেমো ডাটা (১২ জন ছাত্র, ৪টা ব্যাচ) নিজে নিজে বসে যাবে, যাতে ডিজাইনটা সঙ্গে সঙ্গে দেখা যায়। ছাত্র টেবিল খালি থাকলেই শুধু সিড হয়।
- লগইন না থাকলে বা ইন্টারনেট না থাকলে SMS "অপেক্ষমাণ" (pending) হিসেবে লগে থেকে যায় — ডাটা হারায় না।
- পাঠানো হয় ৫০টা করে chunk-এ; সফল হলে ব্যালেন্স অটো রিফ্রেশ হয়।

## Supabase সেটআপ (একবারই)

`supabase/README.md` দেখুন — সারমর্ম: `supabase/send-sms.ts` কোডটা Edge Function হিসেবে `send-sms` নামে deploy করুন (Verify JWT বন্ধ), Secrets-এ Automas-এর `SMS_API_KEY` ও `SMS_SENDER_ID` দিন।

## অ্যাডমিন কীভাবে SMS ক্রেডিট যোগ করবেন

অ্যাপ থেকে ক্রেডিট যোগ করা যায় না। প্ল্যাটফর্ম অ্যাডমিন প্যানেল (`admin.html`) থেকে কোচিংয়ের ক্রেডিট বাড়ান, অথবা Supabase-এ `sms_adjust(cid, delta)` RPC দিয়ে। অ্যাপের "আরও" ট্যাব থেকে Supabase অ্যাকাউন্টে লগইন করে "ব্যালেন্স রিফ্রেশ" চাপলেই নতুন ব্যালেন্স দেখা যাবে।

## টেস্ট চেকলিস্ট

- [ ] অ্যাপ খুললেই ড্যাশবোর্ডে ডেমো ছাত্র/ব্যালেন্স (১,২৪০) দেখা যাচ্ছে
- [ ] ছাত্র ট্যাবে সার্চ ও ব্যাচ ফিল্টার কাজ করছে, নতুন ছাত্র যোগ করা যাচ্ছে
- [ ] হাজিরায় ৩-স্টেট টগল, "সবাই উপস্থিত", তারিখ বদল কাজ করছে; সেভ করলে আবার খুললে সেভ করা হাজিরা দেখাচ্ছে (অফলাইন পারসিস্টেন্স)
- [ ] SMS পেজে টেমপ্লেট এডিট সেভ হচ্ছে
- [ ] নতুন SMS-এ প্রাপক সংখ্যা, অক্ষর/SMS সেগমেন্ট ও মোট খরচ ঠিক হিসাব হচ্ছে (বাংলা ৭০ অক্ষর = ১ SMS)
- [ ] "আরও" ট্যাব থেকে Supabase লগইন ও ব্যালেন্স রিফ্রেশ কাজ করছে
- [ ] লগইনের পর নিজের নম্বরে ১টা টেস্ট SMS গেছে, লগে "পাঠানো হয়েছে" দেখাচ্ছে
- [ ] ইন্টারনেট বন্ধ করে SMS পাঠালে "অপেক্ষমাণ" দেখাচ্ছে, অ্যাপ ক্র্যাশ করছে না

## পরের ধাপ

- রিলিজ বিল্ড: keystore বানিয়ে `flutter build apk --release` + সাইনিং সেটআপ
- অ্যাপ আইকন: 1024×1024 লোগো থাকলে `flutter_launcher_icons` দিয়ে বসানো যাবে
- Pending SMS অটো-রিট্রাই (ইন্টারনেট ফিরলে নিজে নিজে পাঠানো)

---

## English summary

Flutter (Material 3) Android app. All student/batch/attendance/SMS-log data is stored locally with sqflite; the only online parts are Supabase auth, the `sms_wallet` balance read, and the `send-sms` Edge Function (Automas gateway). The GitHub Actions workflow generates the Android scaffold on the runner, builds a debug APK, and uploads it as the `coaching-sms-debug-apk` artifact. Not compiled locally — CI is the verification.
"# coaching-sms" 
