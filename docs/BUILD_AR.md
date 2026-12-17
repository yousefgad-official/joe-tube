# بناء JOE TUBE على GitHub Actions (بدون أي إعداد على جهازك)

الطريقة دي بتطلع لك ملفين جاهزين: `JoeTube-Android-v2.0.0.apk` و`JoeTube-Windows-x64-Setup-v2.0.0.exe`.

## الخطوات

1. اعمل حساب على github.com لو مفيش، وبعدين **New repository** باسم `joetube` واختار **Private** أو **Public**.
2. في صفحة المستودع الفاضي اضغط **uploading an existing file**.
3. فك ضغط `JoeTube-Complete-Source-v2.0.0.zip` على جهازك، واسحب **محتويات** المجلد (مش المجلد نفسه) إلى صفحة الرفع:
   - `lib` و`android` و`windows` و`assets` و`test` و`docs` و`.github` و`pubspec.yaml` و`analysis_options.yaml`.
   - ملف `.github/workflows/build.yml` لازم يتضمنه الرفع، لأنه هو اللي بيشغّل البناء.
4. اضغط **Commit changes**.
5. افتح تبويب **Actions** فوق. هتلاقي شغل اسمه **Build Joe Tube** بدأ لوحده. لو ما بدأش: اختاره من الشمال واضغط **Run workflow**.
6. استنى حوالي ١٠–١٥ دقيقة. أول ما يخلص هتلاقي علامة خضراء.
7. انزل آخر الصفحة عند **Artifacts** ونزّل:
   - `JoeTube-Android` ← فيه ملف APK. فك الضغط، انقل الـAPK على الموبايل، فعّل "تثبيت من مصادر غير معروفة" للمرة الواحدة، وثبّته.
   - `JoeTube-Windows` ← فيه ملف التثبيت EXE لويندوز ١١.

## لو حصل خطأ

- اضغط على الشغل الأحمر وافتح خطوة `flutter build ...` وابعتلي آخر ٣٠ سطر من اللوج.
- لو رفع الـ`.github` مش ظاهر: اعمل **Add file → Create new file** واكتب الاسم `.github/workflows/build.yml` والصق محتواه.

## ملاحظات صريحة

- الـAPK اللي هيطلع من GitHub موقّع بمفتاح debug من Flutter، يعني يتثبت على أي موبايل لكن **مش** صالح للنشر على Google Play. للنشر لازم مفتاح توقيع خاص (الخطوات في `docs/BUILD_INSTRUCTIONS.md`).
- ملف ويندوز بيتولد على runner ويندوز حقيقي، لأن بناء ويندوز مستحيل من لينكس.
