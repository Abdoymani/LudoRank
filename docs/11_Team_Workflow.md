# طريقة الشغل كفريق

## ريبو واحد أساسي

- **الأساسي:** `iso-abdo/LudoRank`، وفرع `main` فيه هو المرجع.
- أي نسخة تانية (fork) زي `Abdoymani/LudoRank` تتحدّث من الأساسي، والتعديلات ترجع له بـ Pull Request.

## الخطوات لكل شغلانة

1. **اسحب آخر تحديث قبل ما تبدأ:**
   ```bash
   git checkout main
   git pull origin main
   ```
   (لو شغال من fork: `git fetch upstream && git merge upstream/main`. ولأول مرة بس: `git remote add upstream https://github.com/iso-abdo/LudoRank.git`)
2. **اعمل branch باسم واضح:**
   ```bash
   git checkout -b fix/tournament-tiebreak
   ```
   أمثلة: `fix/...` للإصلاح، و`feat/...` لميزة جديدة، و`docs/...` للتوثيق.
3. **اشتغل وشغّل الاختبارات** قبل الـ commit: `dart format lib test` و`flutter analyze` و`flutter test` (الـ CI بيفشل لو التنسيق مش مظبوط).
4. **commit برسالة بتشرح** اتعمل إيه وليه.
5. **ارفع وافتح Pull Request** على `main`، واكتب فيه اتعمل إيه وجربته إزاي.
6. **التاني يراجع** ويجرّب، وبعدها merge.
7. سطر في [09_Changelog.md](09_Changelog.md) لو التعديل مهم.

## قواعد تقلل المشاكل

- **ما حدّش يعمل push على `main` مباشرة.**
- **اتفقوا مين ماسك إيه** (مثلاً واحد على قاعدة البيانات والمحرك، والتاني على الشاشات). كده الـ conflicts بتقل.
- **PR صغير أحسن من PR كبير.** بيتراجع أسرع وأسهل ترجع فيه.
- **قاعدة البيانات:** أي تغيير في الجداول لازم:
  1. ترفع `schemaVersion` في `database.dart`.
  2. تكتب migration في `onUpgrade`.
  3. تشغّل `dart run build_runner build --delete-conflicting-outputs`.
  4. تكتب اختبار migration (شوف `test/core/database/schema_v5_test.dart` لأبسط مثال، و`database_migration_test.dart` للترقية من أول نسخة).
  5. تحفظ شكل النسخة الجديدة: `dart run drift_dev schema dump lib/core/database/database.dart drift_schemas/` وبعدين `dart run drift_dev schema generate drift_schemas/ test/core/database/generated/`. اختبار `schema_snapshots_test.dart` بيرقّي كل نسخة قديمة ويقارنها بالتثبيت الجديد.
  ولو ما عملتش كده، الموبايلات اللي عليها النسخة القديمة هتقع.
  - **كل خطوة لازم تنفع تتعاد:** الترقية كلها جوه transaction، بس لو اتقطعت لازم تنفع تتعاد من الأول من غير غلط (استخدم `_addColumnIfMissing` و`_hasColumn`).
  - **قيم الـ migrations القديمة ما تتغيرش:** النصوص زي `'finished'` جوه خطوات الترقية القديمة متكتبة بإيدها عن قصد. في الكود العادي استخدم `MatchStatus.x.dbValue` و`TournamentStatus.x.dbValue` (`core/database/status_values.dart`)، واختبار `status_values_test.dart` بيمنع إن القيم المتخزنة تتغير.
  - **خلي بالك من خطوة 5→6:** بتعيد بناء الجداول من **التعريف الحالي**. لو شلت عمود أو غيّرت اسمه أو ضفت عمود `NOT NULL` من غير قيمة افتراضية، الترقية من نسخة أقدم من 6 ممكن تفشل. جرّب الترقية من v4 قبل أي تغيير زي ده.
- **الطبقات:** ملفات `domain` ما تستوردش `drift` ولا `flutter` ولا أي حاجة من `data`. اللي محتاج قاعدة البيانات يبقى واجهة في `domain` وتنفيذها في `data`، ويتسجل في `injection_container.dart`. ولو حاجة في `core` هتتستورد من `domain` لازم تبقى Dart صافي (زي `core/errors/user_facing_error.dart`). اختبار `test/architecture/domain_layer_test.dart` بيتأكد من ده. الشاشات تستورد من `domain`، ما عدا النسخ الاحتياطي، وشاشة البداية اللي بتفتح قاعدة البيانات بدري، وحفظ قاعدة البيانات لما التطبيق يروح الخلفية في شاشة اللعب (ودول مقصودين).
- **قواعد اللعبة:** أي تغيير لازم يتكتب في [08_Decisions.md](08_Decisions.md) ويكون عليه اختبار.
- **ما ترفعش** ملفات `build/` ولا مفاتيح التوقيع (`key.properties`، `*.jks`).
- **مفاتيح التوقيع على GitHub** في environment اسمها `release`، و`main` بس اللي يقدر يستخدمها. ما تحطش secrets التوقيع في secrets الريبو العادية، وما توسّعش فروع الـ environment لفروع تانية.
- **الـ CI:** كل action في `ci.yml` متثبّت بالـ SHA بتاعه (والنسخة في تعليق جنبه)، والـ token بيقرا بس (`permissions: contents: read`). لو هتضيف action، ثبّتها بنفس الطريقة. وPRs الـ Dependabot اتعامل معاها زي أي PR: راجع وجرّب وبعدين merge.

## لو حصل conflict

```bash
git checkout my-branch
git fetch origin
git merge origin/main      # حل التعارضات في الملفات، وبعدين:
git add .
git commit
flutter test               # اتأكد إن كله لسه شغال
git push
```
