<div dir="rtl" lang="ar">

# دليل المذاكرة والمناقشة — المرحلة الرابعة: طبقة الخدمات والواجهة البرمجية FastAPI

الهدف من الملف ده إننا نذاكر سوا إزاي الطبقة التالتة `services/` والطبقة الرابعة `api/` في [main.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/main.py) بيربطوا تطبيق Flutter Web بمحرك الذكاء الاصطناعي في `domain/` و `core/` بدون أي تسريب لـ HTTP أو Pydantic جوا خوارزميات الـ GA والـ MA، وإزاي دورة حياة المهام غير المتزامنة Async Job Lifecycle بتشتغل من لحظة إرسال الطلب لحد عرض النتايج والرسومات.

---

## أولًا: إزاي `services/` و `api/` بيربطوا Flutter بمحرك الـ AI بدون كسر العزل؟

في المعمارية الرباعية 4-Layer Architecture، كل طبقة ليها مسؤولية محددة وممنوع تتخطاها:

- **الطبقة الرابعة `backend/app/api/`:** دي بوابة الـ HTTP فقط، وموجودة في [schemas.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/api/schemas.py) و [routes.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/api/routes.py). مهمتها تستقبل JSON من Flutter، وتتحقق من صحة الأنواع بـ Pydantic v2، وترجع HTTP Status Codes الدقيقة زي `200` و `202` و `404` و `409` و `422` حسب عقد `shared/openapi_contract.yaml`. ومفيهاش أي منطق جدولة أو تحسين.
- **الطبقة التالتة `backend/app/services/`:** دي طبقة التنسيق Application Services، ومعزولة تمامًا عن FastAPI والـ HTTP. بتستقبل قاموس Python عادي `dict` وتحوله لكائن `TimetableProblem`، وتدير التحقق الدلالي في `validator.py`، والتشغيل العادل في `runner_service.py`، وإدارة المهام في الخلفية في `job_manager.py`، وكمان خدمات داخلية زي `scenario_generator.py` و `plot_exporter.py`.
- **الطبقتان الأولى والتانية `domain/` و `core/`:** بيفضلوا Pure Python 100% وميعرفوش أصلًا إن فيه ويب أو FastAPI، وبياخدوا `TimetableProblem` ويرجعوا `OptimizationResult`.

### خريطة ربط الطبقات من Flutter لحد الـ AI Core

<div dir="ltr">

```mermaid
flowchart LR
    UI["Flutter Web (api_client.dart)"] -->|"HTTP JSON (7 Endpoints)"| API["Layer 4: api/routes.py + schemas.py"]
    API -->|"dict payload"| VAL["Layer 3: services/validator.py"]
    API -->|"submit_optimize / submit_compare"| JM["Layer 3: services/job_manager.py"]
    JM -->|"ThreadPoolExecutor"| RUN["Layer 3: services/runner_service.py"]
    RUN -->|"TimetableProblem + RunConfig"| CORE["Layer 2: core/GeneticAlgorithm & MemeticAlgorithm"]
    CORE -->|"FitnessEvaluator"| DOM["Layer 1: domain/TimetableProblem & Chromosome"]
```

</div>

### نقاط الـ REST السبعة المعتمدة في `routes.py`

1. **نقطة `GET /api/health`:** بترجع `200` مع `{"status": "ok"}` عشان Flutter تتأكد إن السيرفر شغال.
2. **نقطة `POST /api/validate`:** بتشغل `validate_problem` وترجع `200` مع `ValidationResult` اللي فيها `errors` المانعة للتشغيل و `warnings` الاسترشادية للسعة.
3. **نقطة `POST /api/optimize`:** بتفحص المشكلة والإعدادات وترجع `202 Accepted` مع `{"job_id": "...", "status": "queued"}` أو `409` لو فيه مهمة شغالة حاليًا أو `422` لو البيانات غير صالحة.
4. **نقطة `POST /api/compare`:** بتبدأ مقارنة GA ضد MA على نفس المدخلات والـ `seed` وترجع `202 Accepted` بحالة `"queued"`.
5. **نقطة `GET /api/jobs`:** بترجع قائمة ملخصات المهام السابقة بترتيب الأحدث أولًا مع `limit` و `offset`.
6. **نقطة `GET /api/jobs/{job_id}`:** نقطة الـ Polling اللي بترجع الحالة الكاملة `Job` والـ `progress` والـ `results` لحظة بلحظة.
7. **نقطة `POST /api/jobs/{job_id}/cancel`:** بتطلب إيقافًا تعاونيًا للمهمة وبترجع `202` بحالة `"cancelling"` لو كانت شغالة أو `200` بحالة `"cancelled"` لو كانت لسه في الطابور `queued`.

---

## ثانيًا: دورة حياة المهام غير المتزامنة Async Job Lifecycle وليه مش Synchronous؟

### ليه الطلب المتزامن Synchronous HTTP هيفشل على الجداول الكبيرة؟

خوارزميات GA و MA على مشكلة كبيرة زي `sample_large.json` أو سيناريوهات Stress Test ممكن تاخد عدة ثواني لحد 10 أو 15 ثانية عشان تخلص 15000 تقييم. لو عملنا `POST /api/optimize` ينتظر النتيجة في نفس طلب الـ HTTP:

- المتصفح أو Flutter Web (`ApiClient.timeout = 15s`) ممكن يعمل Timeout ويفصل الاتصال فجأة.
- واجهة المستخدم هتتجمد ومش هتعرف تعرض Generation Progress Bar ولا تقدر تبعت زر Cancel يوقف البحث في النص.

### إزاي دورة الحياة غير المتزامنة بتشتغل في `job_manager.py`؟

في ملف [job_manager.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/services/job_manager.py) استخدمنا `ThreadPoolExecutor` مع `threading.Lock` و `threading.Event` لكل مهمة، بالخطوات دي:

1. **القبول الفوري `202 Accepted`:** أول ما Flutter تبعت `POST /api/optimize` أو `POST /api/compare`، دالة `_submit` بتنشئ سجل المهمة بحالة `"queued"` وتبعته للـ Background Thread وترجع فورًا `{"job_id": "...", "status": "queued"}` في أجزاء من الثانية.
2. **التشغيل والتقدم الحي `running`:** أول ما الـ Worker يبدأ، الحالة بتتحول إلى `"running"` ويتسجل `started_at` بتوقيت UTC، ومع نهاية كل جيل دالة `on_progress` بتحدّث حقل `progress` بأمان تحت الـ Lock.
3. **الاستعلام الدوري Polling:** تطبيق Flutter بيبعت `GET /api/jobs/{job_id}` كل `400ms` عشان يحدث شريط التقدم والرسم الحي، ولأن الـ `JobManager` بيستخدم `threading.Lock` و `copy.deepcopy`، القراءة دايمًا متسقة ومبتحصلش أي مشاكل تزامن Race Conditions.
4. **الإلغاء التعاوني Cooperative Cancellation:** لما المستخدم يدوس Cancel، نقطة `POST /api/jobs/{job_id}/cancel` بتشغّل `record.cancel_event.set()` وترجع `202` بحالة `"cancelling"`. الخوارزمية في `core/` بتفحص `should_cancel()` في كل خطوة وبتقف بأدب مع إرجاع أفضل جدول وصلتله لحد لحظة الإلغاء، وبعدها الحالة بتتحول إلى `"cancelled"`.
5. **الحالات الستة الدقيقة في `JobStatus`:** الكود ملتزم تمامًا بالحالات الستة المطلوبة في Flutter وهي `queued` و `running` و `cancelling` كحالات نشطة، و `completed` و `cancelled` و `failed` كحالات نهائية، ومبنستخدمش كلمة `"processing"` أبدًا.

---

## ثالثًا: إزاي `runner_service.py` بيضمن مقارنة علمية عادلة بين GA و MA؟

في ملف [runner_service.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/services/runner_service.py)، دالة `RunnerService.run_compare` بتنفذ المقارنة بالضوابط العلمية دي:

- **نفس نسخة المشكلة بالضبط:** الـ `JobManager` بياخد Snapshot معزولة من `problem` ويبني كائن `TimetableProblem` واحد بيتبعت للخوارزميتين بنفس ترتيب المواد والمحاضرين والقاعات.
- **نفس الـ `seed` المعزول:** الـ GA بتبدأ بـ `random.Random(config.seed)`، ولما تخلص بتبدأ الـ MA بـ `random.Random(config.seed)` من الأول، فالاتنين بيبدأوا بنفس الجيل الابتدائي العشوائي بالمللي.
- **نفس ميزانية التقييم `evaluation_budget`:** كل تقييم سواء في الـ GA أو في البحث المحلي للـ MA بيتخصم من نفس الحد الأقصى `config.evaluation_budget`، ومعاملات البحث المحلي بتتقرأ مباشرة من `local_search.elite_fraction` و `local_search.max_attempts`.
- **حفظ نتيجة GA فورًا أثناء تشغيل MA:** أول ما GA تخلص، الـ Callback `on_ga_complete` بيكتب نتيجتها في `results["ga"]` فورًا بينما `results["ma"]` لسه `null` و `progress.algorithm` يتحول إلى `"ma"`, وده مطابق 100% لملف `job_progress.json` في اختبارات باهي.

---

## رابعًا: أهم 5 أسئلة متوقعة في المناقشة TA Defense Q&A

- **السؤال الأول: ليه السيرفر بيدعم تقديم واجهة Flutter المبنية StaticFiles من جوا `main.py`؟**
  - في [main.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/main.py)، لما نعمل `flutter build web` ونشغل FastAPI، السيرفر بيربط مجلد `frontend/build/web` على المسار الرئيسي `/` بعد مسارات `/api/*`. الميزة الحاسمة وقت المناقشة هي تشغيل التطبيق كله من سيرفر واحد على `localhost:8000` بضغطة واحدة بدون أي مشاكل CORS أو تشغيل طرفيتين، ولو المجلد مش موجود أثناء التطوير، السيرفر بيشتغل كـ API فقط مع CORS مفتوح لـ `localhost`.

- **السؤال الثاني: ليه ردود JSON في `schemas.py` و `job_manager.py` بتبعت حقول `null` صراحة ومبتستخدمش `exclude_none=True`؟**
  - لأن تطبيق Flutter بيستخدم دالة صارمة اسمها `JsonParse.requireField` بتعمل فحص `map.containsKey(key)` قبل ما تقرأ القيمة، فلو مفتاح زي `started_at` أو `finished_at` أو `progress` أو `results.ma` أو `error` اختفى من الـ JSON بدل ما يتبعت كـ `null`، Flutter هيرمي `FormatException` فورًا. عشان كده التزمنا في [schemas.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/api/schemas.py) و [job_manager.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/services/job_manager.py) بإرسال كل المفاتيح صراحة حتى لو قيمتها `null`.

- **السؤال الثالث: إيه الفرق بين `POST /api/validate` وبين أخطاء `422` في `POST /api/optimize`؟**
  - نقطة `POST /api/validate` مصممة عشان تفحص بيانات المستخدم وهي لسه بتتكتب في شاشة Problem Setup وترجع HTTP `200` مع `ValidationResult` فيه `errors` و `warnings` عشان شريط التحقق السفلي يعرضها بدون ما يعتبر الطلب فشل شبكيًا. أما في `POST /api/optimize` و `POST /api/compare` فدي نقاط تشغيل فعلية؛ لو المشكلة أو إعدادات الخوارزمية فيها خطأ بنرفض بدء المهمة فورًا بـ `422 Unprocessable Entity` جوا غلاف `ApiErrorDetail` الموحد.

- **السؤال الرابع: ليه `POST /api/optimize` بترجع `409 Conflict` لو فيه مهمة شغالة حاليًا؟**
  - عشان نحافظ على استقرار استهلاك المعالج والذاكرة أثناء التجارب والعرض الحي، `JobManager` بيسمح بمهمة تحسين واحدة نشطة في المرة (`max_workers=1`). لو المستخدم أو التبويب حاول يبدأ مهمة جديدة وفيه مهمة لسه في حالة `queued` أو `running` أو `cancelling`، السيرفر بيرجع `409 Conflict` بوضوح وFlutter وقتها بتفتح سجل المهام تلقائيًا.

- **السؤال الخامس: فين راحت خدمات توليد السيناريوهات `scenario_generator.py` وتصدير الرسومات `plot_exporter.py` طالما ملهمش Endpoints؟**
  - التزامًا بمبدأ Contract Is Law في `AGENTS.md`، مفيش أي Endpoint في FastAPI غير السبعة اللي Flutter بتناديهم فعليًا. عشان كده خليناهم خدمات Python داخلية نقية في طبقة `services/` عشان تستخدمهم سكريبتات التجارب العلمية `experiments/run_benchmarks.py` في المرحلة الخامسة لتوليد رسومات الـ 300 DPI PNG للتقرير من غير ما نزحم واجهة الـ REST بمسارات غير مستهلكة.

</div>
