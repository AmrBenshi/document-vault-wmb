# Phase 6 — Firebase Setup (Android)

هذا الدليل يفعّل الخدمات الحقيقية في Document Vault. النسخة قبل الإعداد تعمل محلياً في وضع Guest؛ لا تستخدم حسابات وهمية أو خادماً تجريبياً في التطبيق.

## 1. إنشاء مشروع Firebase

1. افتح https://console.firebase.google.com/ وسجّل الدخول.
2. أنشئ مشروعاً جديداً (مثلاً Document Vault). Analytics ليست مطلوبة.
3. من Project Overview اختر إضافة تطبيق Android.
4. أدخل Android package name بدقة: `com.amrbenshi.document_vault`. لا تستخدم اسم مجلد المشروع أو اسم التطبيق بدلاً منه.
5. نزّل `google-services.json` وضعه في:

   `document_vault/android/app/google-services.json`

   لا تغيّر اسم الملف أو package name. لا يحتاج تسجيل Email/Password إلى SHA-1. إن ظهر طلب SHA عند التسجيل فهو اختياري لهذه الطريقة.
6. لا تضف أسطر Gradle من جديد: Google Services plugin موجود ويُفعّل تلقائياً عند وجود الملف. يستعمل تطبيق Android موارد Firebase الناتجة من هذا الملف، لذلك لا يلزم FlutterFire CLI أو firebase_options.dart لهذا المشروع Android-only.

## 2. تفعيل Authentication

من Build > Authentication > Get started > Sign-in method فعّل Email/Password ثم Save. لا تفعّل Email link أو أساليب إضافية. التطبيق يتيح Create account وSign in وSign out في Settings.

## 3. إنشاء Cloud Firestore

من Build > Firestore Database > Create database اختر قاعدة البيانات الافتراضية `(default)` وStandard edition إن ظهرت، وحدد Location مناسباً (اختيار الموقع طويل الأمد). اختر Production mode، وليس Test mode. من تبويب Rules انسخ **كامل** محتوى `firestore.rules` المرفق ثم Publish.

المسارات تُنشأ عند أول مزامنة ناجحة:

```text
users/{uid}/categories/{category_id}
users/{uid}/documents/{doc_id}
```

لا يلزم إنشاء مجموعة users أو مستند المستخدم يدوياً؛ Firestore يسمح بالمجموعات الفرعية دون مستند أب موجود. القواعد تربط الوصول بمعرّف الحساب الحقيقي وتتحقق من الحقول ومن وجود التصنيف الأب. لا تستخدم قاعدة مفتوحة مثل allow read, write: if true. لا تحتاج Service Account أو مفاتيح Admin SDK داخل التطبيق.

## 4. بناء التطبيق على Android

افتح مجلد document_vault في VSCode ثم نفّذ من PowerShell:

```powershell
flutter clean
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter run -d 8a3801d
```

إذا لم يكن هذا المعرّف متصلاً استخدم `flutter devices` لمعرفة المعرّف. بعد الاختبار:

```powershell
flutter build apk --debug
```

المخرج: `build/app/outputs/flutter-apk/app-debug.apk`. ولنسخة ARM64 فقط:

```powershell
flutter build apk --debug --target-platform android-arm64
```

يجب إعادة البناء بعد إضافة ملف الإعداد؛ تثبيت APK غير المُعد لا يفعّل Firebase. استخدم مفتاح التوقيع المحلي السابق للحفاظ على قاعدة بيانات تطبيقك عند التحديث. لا تحذف التطبيق أو بياناته لحل تعارض توقيع دون أخذ نسخة احتياطية.

## 5. اختبارات قبول حقيقية على الهاتف

- افتح Settings. يجب أن يظهر Guest mode بدلاً من Firebase setup required.
- اختر Sign in or register ثم Create a new account. أدخل بريداً وكلمة مرور من 6 أحرف على الأقل. تحقق من الحساب في Authentication > Users.
- عند الدخول تُفتح قاعدة محلية خاصة بالحساب؛ قاعدة الضيف محفوظة ومفصولة. أنشئ Category واحفظ Document جديداً داخل حسابك (لا تختبر ببيانات خاصة).
- اضغط Sync now أو انتظر المزامنة التلقائية. تأكد من Up to date وPending records: 0. افحص المستند والتصنيف في Firestore.
- فعّل وضع الطيران. أنشئ مستنداً، عدّل مستنداً آخر، واحذف مستنداً. يجب أن يبقى CRUD وOCR والبحث والإحصاءات فعالاً محلياً؛ ستظهر حالة Cloud unavailable أو Changes pending.
- أغلق التطبيق وافتحه دون إنترنت مع الإبقاء على الجلسة: يجب أن تظهر قاعدة بيانات الحساب نفسها. تسجيل الدخول الأول أو بعد تسجيل الخروج يتطلب الإنترنت.
- أعد الإنترنت. تعمل المحاولة التلقائية عند التعديلات واستئناف التطبيق، ودورياً كل 30 ثانية أثناء عمل التطبيق. انتظر انتهاء عمليات الشبكة أو استخدم Sync now. تحقق أن Pending records يعود إلى 0 وأن is_deleted صحيح للسجلات المحذوفة في Firestore.
- اختبر الهاتف الثاني بالحساب نفسه: يجب تنزيل السجلات والنصوص والتصنيفات وبيانات AI وتحديثها. الصور الأصلية ليست جزءاً من المزامنة، لذلك لا تظهر الصورة على جهاز لم يحفظها محلياً.
- سجّل الخروج ثم سجّل الدخول بحساب آخر. لا يجب أن تظهر مستندات الحساب الأول. سجّل العودة للحساب الأول وتأكد من بقائها. اختبر عودة Guest mode وبياناته المستقلة.
- راجع Rules Simulator إن توفر: اطلب قراءة مسار حساب A بمعرّف حساب B؛ يجب رفضها، وكذلك القراءة غير المصادق عليها. جرّب قراءة صاحب الحساب وقبولها.

## 6. معالجة المشكلات

| الحالة | الإجراء |
|---|---|
| Firebase setup required | تأكد من مكان google-services.json وتوافق package name وأعد البناء |
| Email sign-in is not enabled | فعّل Email/Password في Firebase Authentication |
| Cloud access denied | تأكد من Firestore Production rules المنشورة والمشروع الصحيح |
| Cloud unavailable | تحقق من الاتصال والإنترنت وإعداد Firestore؛ البيانات المحلية محفوظة |
| Pending لا يعود إلى 0 | افحص Rules، الاتصال وصحة ساعة الهاتف، وحجم المستند (Firestore يحد حجم المستند الواحد) |
| Android SDK Platform 34 missing | ثبّت Android SDK Platform 34 إذا لم تكن موجودة، واقبل تراخيص SDK مع `flutter doctor --android-licenses` |

## 7. ملاحظات معمارية

- SQLite/Drift هو مصدر الواجهة حتى مع الاتصال؛ Firestore لا يحل محله.
- كل تعديل يغيّر updated_at ويعيد is_synced إلى false. السجلات المحذوفة tombstones، فلا يعيد جهاز قديم إظهارها عند المزامنة. بعد قراءة نسخة مطابقة من الخادم فقط يصبح is_synced=true.
- حل التعارض Last-Write-Wins حسب updated_at، مع تفضيل الحذف عند التعادل وحسم ثابت للتعادل النهائي. يعتمد على صحة ساعة الجهاز؛ ليس دمجاً نصياً لتعديلين متزامنين.
- تدار الجلسة بواسطة Firebase Auth SDK. تحفظ نسخة ID token داخل Flutter Secure Storage، وتُحدّث مع idTokenChanges وتُزال عند تسجيل الخروج. لا تُخزّن كلمة المرور ولا تُستخدم نسخة token لتجاوز التحقق من Firebase.
- الصور محفوظة داخل الجهاز. تُرسل للمزامنة بيانات المستند النصية وبيانات التصنيف ونتائج AI. لا يُرفع image_local_path ولا ملف الصورة. لا توجد خدمة Firebase Storage إضافية.
- بيانات الضيف القديمة لا تُنقل تلقائياً للحساب؛ يظل المستخدم قادراً على الوصول إليها بتسجيل الخروج. هذا يمنع خلط محتوى مستخدمين أو رفع مستندات دون اختيار صريح.
- المزامنة تجري أثناء عمل التطبيق (لا خدمة مزامنة في الخلفية بعد إيقافه). نسخة APK غير المُعدة تختبر النظام المحلي فقط. يلزم مشروع Firebase حقيقي للتحقق النهائي من Authentication وFirestore وAndroid KeyStore.

## المراجع الرسمية

- https://firebase.google.com/docs/flutter/setup
- https://firebase.google.com/docs/auth/flutter/password-auth
- https://firebase.google.com/docs/firestore/security/get-started
- https://firebase.google.com/docs/firestore/manage-data/transactions
