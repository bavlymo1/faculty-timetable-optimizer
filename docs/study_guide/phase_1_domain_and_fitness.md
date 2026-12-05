<div dir="rtl" lang="ar">

# دليل المذاكرة والمناقشة — المرحلة الأولى: طبقة النطاق ودالة التقييم

الهدف من الملف ده إننا نذاكر سوا كل تفصيلة في طبقة النطاق Domain Layer ودالة التقييم Fitness Function جوا مجلد `backend/app/domain/` قبل مناقشة المشروع TA Defense، ونفهم كل كلاس ودالة ومعادلة مربوطة إزاي بملف التعاقد `shared/openapi_contract.yaml` وبواجهة Flutter.

---

## أولًا: المعمارية وتدفق البيانات في طبقة Domain

طبقة `backend/app/domain/` هي الطبقة الأولى Layer 1 في المعمارية الرباعية 4-Layer Clean Architecture، ومكتوبة بالكامل بـ Pure Python من غير أي استيراد لمكتبات الويب زي FastAPI أو Pydantic أو Starlette أو HTTPX، وكمان معزولة تمامًا عن طبقات `core/` و `services/` و `api/`.

### ليه عملنا العزل التام ده؟

- **سرعة الحسابات:** خوارزميات GA و MA بتعمل آلاف التقييمات خلال التشغيل، وميزانية التقييم evaluation_budget ممكن توصل إلى 15000 تقييم أو أكتر، فالتعامل مع هياكل Python البسيطة و dataclasses أسرع بكتير من تمرير كل حل على Pydantic في كل جيل.
- **سهولة الاختبار وإعادة الاستخدام:** نقدر نشغل طبقة domain مباشرة في pytest أو من سطر الأوامر أو في تجارب run_benchmarks.py من غير ما نشغل سيرفر ويب أصلًا.
- **حماية الكود:** لو حصل أي تعديل في شكل الـ API أو مسارات HTTP في طبقة `api/`، المنطق الرياضي في طبقة domain مش هيتأثر نهائيًا.

### خريطة تدفق البيانات Data Flow

<div dir="ltr">

```mermaid
flowchart LR
    JSON["OpenAPI Problem JSON (sample_small.json)"] -->|"TimetableProblem.from_dict()"| PROB["problem.py: TimetableProblem + SessionUnit[] (S1..SK)"]
    PROB -->|"TimetableChromosome.random(problem, rng)"| CHROM["chromosome.py: TimetableChromosome genes = [(day_idx, slot_idx, room_idx), ...]"]
    CHROM -->|"decode(problem)"| ASSIGN["entities.py: ScheduledAssignment[] -> OpenAPI Assignment"]
    PROB --> FIT["fitness.py: FitnessEvaluator"]
    CHROM -->|"evaluate(chromosome)"| FIT
    FIT -->|"returns"| EVAL["FitnessEvaluation: (hard_violations, soft_penalty), clashing_indices, soft_issue_indices, constraint_details"]
    EVAL -->|"clashing_indices / soft_issue_indices"| MA["Phase 3: TwoPhaseLocalSearch (MA)"]
    EVAL -->|"breakdown + constraint_details"| UI["Flutter UI: TimetableTab & ConstraintAnalysisTab"]
```

</div>

### دور كل ملف من الملفات الخمسة

- **ملف `__init__.py`:** نقطة التصدير الموحدة Public API للطبقة كلها عبر `__all__`، وبيعيد تصدير الكيانات و `TimetableProblem` و `TimetableChromosome` و `FitnessEvaluator`.
- **ملف `entities.py`:** بيعرّف الكيانات الثابتة Immutable Dataclasses باستخدام `@dataclass(frozen=True, slots=True)` عشان تطابق `shared/openapi_contract.yaml`، ودي بتشمل `Course` و `Lecturer` و `Classroom` و `StudentGroup` و `ElectivePair` و `WorkingSchedule` و `SessionUnit` و `ScheduledAssignment`.
- **ملف `problem.py`:** فيه كلاس `TimetableProblem` اللي بيبني المشكلة ديناميكيًا من مدخلات المستخدم بدون أي بيانات ثابتة Zero Hardcoded Data، وبيجهز جداول بحث سريعة O(1) زي `course_to_group_ids` و `elective_partners`، وبيفك مصفوفة الساعات `requirements_matrix` إلى جلسات ذرية `sessions` من `S1` لحد `SK`، وكمان فيه دوال `from_dict` و `to_dict`.
- **ملف `chromosome.py`:** فيه كلاس `TimetableChromosome` اللي بيمثل الجدول بالترميز المباشر للجلسات ذات الساعة الواحدة، ومعاه التوليد العشوائي المعزول عبر دالة `random` وفحص الحدود عبر `validate_bounds` والنسخ عبر `clone` وفك التشفير عبر `decode`.
- **ملف `fitness.py`:** فيه كلاس `FitnessEvaluator` اللي بيحسب القيود الصلبة H1 و H2 و H3 والقيود المرنة S1 و S2، وبيطلع الترتيب المعجمي Lexicographic Ranking والمؤشرات المتعارضة للبحث المحلي `clashing_indices` و `soft_issue_indices` وتفاصيل المخالفات `constraint_details` اللي بتظهر في Flutter.

---

## ثانيًا: شرح الترميز المباشر Direct 1-Hour Session Encoding

### إزاي بنحول مصفوفة المتطلبات M إلى جينات؟

في دالة `__init__` جوا كلاس `TimetableProblem` في ملف [problem.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/domain/problem.py):

- عندنا مصفوفة المتطلبات `requirements_matrix` واللي رمزها الرياضي $M$ بأبعاد $|L| \times |C|$، وكل خانة $M_{i,j}$ فيها رقم صحيح أكبر من أو يساوي صفر بيمثل عدد ساعات التدريس الأسبوعية المطلوبة من المحاضر $l_i$ للمادة $c_j$.
- بنفرد المصفوفة دي Flatten بترتيب ثابت: بنلف على قائمة `lecturers` بالترتيب، وجوا كل محاضر بنلف على قائمة `courses` بالترتيب، ولو عدد الساعات `hours` أكبر من صفر بننشئ عدد `hours` من الوحدات الذرية `SessionUnit` بحيث كل وحدة مدتها ساعة واحدة فقط.
- إجمالي عدد الجينات أو طول الكروموسوم $K$ بيتحسب بالمعادلة دي:

<div dir="ltr">

$$K = \sum_{i=1}^{|L|} \sum_{j=1}^{|C|} M_{i,j}$$

</div>

- كل وحدة `SessionUnit` بتتخزن جوا `problem.sessions` ومعاها مسبقًا بياناتها الثابتة: المعرّف `session_id` من `S1` لحد `SK` وهو نفسه اللي واجهة Flutter بتستخدمه عشان تلوّن الحصص المتعارضة بالأحمر، ومعاها `course_id` و `lecturer_id` و `group_ids` اللي بنجيبهم من جدول `course_to_group_ids`.

**مثال عملي من ملف العينة `sample_small.json`:**

- عندنا محاضرين `L1` و `L2` ومادتين `C1` و `C2`، والمصفوفة بتقول إن `L1` بيدرّس `C1` ساعتين، و `L2` بيدرّس `C2` ساعتين.
- يبقى مجموع الجلسات $K = 2 + 2 = 4$ جلسات بالترتيب ده:
  - الجلسة `S1` في الفهرس `0` للمادة `C1` مع المحاضر `L1` والمجموعة `G1` للساعة رقم `1`.
  - الجلسة `S2` في الفهرس `1` للمادة `C1` مع المحاضر `L1` والمجموعة `G1` للساعة رقم `2`.
  - الجلسة `S3` في الفهرس `2` للمادة `C2` مع المحاضر `L2` والمجموعة `G2` للساعة رقم `1`.
  - الجلسة `S4` في الفهرس `3` للمادة `C2` مع المحاضر `L2` والمجموعة `G2` للساعة رقم `2`.

### شكل الكروموسوم جوا ملف `chromosome.py`

في ملف [chromosome.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/domain/chromosome.py)، الكروموسوم $X$ عبارة عن قائمة من الجينات بطول ثابت $K$:

<div dir="ltr">

$$X = [\text{Gene}_0, \text{Gene}_1, \dots, \text{Gene}_{K-1}], \qquad \text{Gene}_k = (d_k, s_k, r_k)$$

</div>

- القيمة $d_k$ هي رقم صحيح Strict Int من `0` إلى `num_days - 1` بتمثل فهرس اليوم في `working_schedule.days`.
- القيمة $s_k$ هي رقم صحيح من `0` إلى `slots_per_day - 1` بتمثل فهرس الساعة في `working_schedule.slots`.
- القيمة $r_k$ هي رقم صحيح من `0` إلى `num_rooms - 1` بتمثل فهرس القاعة في `rooms`.
- التوليد العشوائي في دالة `TimetableChromosome.random` بياخد كائن `rng: random.Random` معزول ومش بيلمس الـ `random` العام بتاع بايثون أبدًا، وده عشان لو شغلنا الخوارزمية مرتين بنفس الـ `seed` يطلع نفس النتائج بالمللي Determinism.
- دالة `validate_bounds` بتتأكد إن طول الكروموسوم بيساوي `K` وإن كل إحداثي جوا حدود الأيام والفترات والقاعات.
- دالة `decode` بتحول قائمة الجينات إلى قائمة `ScheduledAssignment` جاهزة للتحويل إلى JSON عبر `to_dict`.

### ليه الترميز ده بيلغي 5 قيود صلبة بالبناء By Construction؟

في الطرق التقليدية لو عملنا تمثيل لجدول فاضي بالكامل، ممكن خوارزمية التطور تنسى حصة أو تكرر مادة أو تحط حصة بره وقت الكلية، لكن في Direct 1-Hour Session Encoding القواعد الخمسة الجاية مضمونة بصفر مخالفات من البداية:

1. **استيفاء ساعات كل مادة:** طول الكروموسوم ثابت بيساوي $K = \sum M_{i,j}$، وكل جين بيمثل ساعة تدريس فعلية، فمستحيل مادة تاخد ساعات أقل أو أكتر من المطلوب.
2. **صحة ربط المحاضر بالمادة:** كل `SessionUnit` شايلة معاها ثنائي `lecturer_id` و `course_id` بشكل ثابت من المصفوفة، فمستحيل محاضر يتسجل لمادة مش بتاعته.
3. **عدم ضياع أو تكرار أي جلسة:** كل فهرس $k$ من `0` إلى `K - 1` موجود مرة واحدة فقط في الكروموسوم.
4. **الالتزام بأيام وساعات العمل:** كل قيم $d_k$ و $s_k$ محصورة جوا `[0, num_days)` و `[0, slots_per_day)`، فمستحيل جلسة تقع بره جدول العمل الرسمي.
5. **منع مشاكل تقسيم الساعات:** لأننا مثبتين القاعدة 1 Hour = 1 Slot، مفيش تعقيد تقسيم `2h+1h` ولا تعارض أطوال فترات، وده بيصغر Search Space جدًا ويسرع وصول GA و MA للحل.

---

## ثالثًا: شرح تفصيلي لدالة التقييم `fitness.py`

دالة `FitnessEvaluator.evaluate` في ملف [fitness.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/domain/fitness.py) بتلف على جينات الكروموسوم لفة واحدة فقط Single Pass وتجمع البيانات في 5 حاويات Buckets، وبعدين تحسب القيود الصلبة والمرنة وتجهز المؤشرات والسجلات.

### أ. القيود الصلبة Hard Constraints — لازم تساوي صفر

- **أولًا H1 تعارض المحاضر `lecturer_conflict`:** بنجمع فهارس الجينات في `lecturer_buckets` بالمفتاح `(day_idx, slot_idx, lecturer_id)`، ولو لقينا محاضر واحد عنده $n \ge 2$ جلسات في نفس اليوم ونفس الساعة بنحسب `n - 1` مخالفة ونضيفها في `lecturer_conflicts`.
- **ثانيًا H2 تعارض القاعة `room_conflict`:** بنجمع فهارس الجينات في `room_buckets` بالمفتاح `(day_idx, slot_idx, room_idx)`، ولو نفس القاعة محجوزة لعدد $n \ge 2$ جلسات في نفس الوقت بنحسب `n - 1` مخالفة ونضيفها في `room_conflicts`.
- **ثالثًا H3 تعارض المجموعات الطلابية `group_conflict`:** بنجمع فهارس الجينات في `group_buckets` بالمفتاح `(day_idx, slot_idx, group_id)` لكل مجموعة بتدرس المادة إجباري، ولو نفس المجموعة عندها $n \ge 2$ جلسات متزامنة بنحسب `n - 1` مخالفة ونضيفها في `group_conflicts`.

إجمالي القيود الصلبة بيتحسب بالمعادلة دي:

<div dir="ltr">

$$\text{Hard}(X) = H_1(X) + H_2(X) + H_3(X)$$

</div>

ليه بنجمع `len(idxs) - 1` مش `1` فقط؟ لأن وجود 3 حصص متصادمين في نفس القاعة أسوأ من حصتين ومحتاج تعديلين لحله، فده بيدي للخوارزمية تدرج واضح Fitness Gradient يوجّه البحث نحو تقليل الصدامات خطوة بخطوة.

### ب. القيود المرنة Soft Constraints — بنقللها لأقل قيمة ممكنة

- **أولًا S1 تداخل المواد الاختيارية `elective_overlap` بوزن 5:** بنستخدم `slot_course_buckets` عشان نفحص كل زوج مواد اختيارية `ElectivePair` في نفس اليوم ونفس الساعة، ولو المادة الأولى موجودة بعدد `len(idxs_a)` والتانية موجودة بعدد `len(idxs_b)` في نفس التوقيت بنحسب عدد التداخلات `len(idxs_a) * len(idxs_b)` ونضيفه في `elective_overlaps`. السبب في إن الوزن `5` هو إن منع تعارض الاختياري بيدي الطالب حرية يختار توليفات مواد أكتر زي ما المشروع طالب بالظبط، فوزنه أعلى من فجوة انتظار ساعة واحدة.
- **ثانيًا S2 فجوات الانتظار اليومية للطلاب `student_gap` بوزن 1:** بنستخدم `group_day_slots` عشان نشوف الفترات اللي فيها حصص لكل مجموعة طلابية في كل يوم، ولو المجموعة عندها فترتين مختلفتين أو أكتر في نفس اليوم بنرتب الفترات `occupied_slots` ونحسب عدد ساعات الفراغ اللي بين أول وآخر حصة بالمعادلة دي:

<div dir="ltr">

$$S_2(X) = \sum_{g \in G} \sum_{d=0}^{D-1} \max\!\Big(0,\; (\max(S_{g,d}) - \min(S_{g,d}) + 1) - |S_{g,d}|\Big)$$

</div>

**مثال عددي يوضح حساب الفجوات:** لو المجموعة `G1` عندها حصص يوم الأحد عند الفترات `0` و `2` و `4` اللي هما الساعات `09:00` و `11:00` و `13:00`، يبقى `min_slot = 0` و `max_slot = 4` وعدد الفترات المحتلة `3`، إذن عدد الفجوات هو `(4 - 0 + 1) - 3 = 2` فجوتين عند الساعتين `10:00` و `12:00`، وبيتسجلوا مباشرة في حقل `ConstraintDetail.slots`.

إجمالي العقوبة المرنة بيتحسب في `ConstraintBreakdown.soft_penalty` بالمعادلة دي:

<div dir="ltr">

$$\text{Soft}(X) = 5 \cdot S_1(X) + 1 \cdot S_2(X)$$

</div>

### ج. الترتيب المعجمي مقابل العقوبة القياسية Lexicographic vs Scalar

- **المقارنة المعجمية Lexicographic Comparison:** جوا الخوارزميات بنقارن الحلول بالزوج المرتب `(hard_violations, soft_penalty)` عبر `fitness_tuple` ودوال `is_better_than` و `compare_fitness`، بحيث الحل $X_1$ يكون أفضل من $X_2$ لو حقق الشرط ده:

<div dir="ltr">

$$\text{Hard}(X_1) < \text{Hard}(X_2) \quad \text{or} \quad \big(\text{Hard}(X_1) = \text{Hard}(X_2) \;\land\; \text{Soft}(X_1) < \text{Soft}(X_2)\big)$$

</div>

الفايدة الكبيرة هنا إن أي حل مقبول Feasible فيه `Hard = 0` حتى لو عقوبته المرنة `200` بيفضل أحسن من أي حل غير صالح فيه `Hard = 1` و `Soft = 0`، يعني الجدوى ليها أولوية مطلقة على الجودة.

- **العقوبة القياسية والملاءمة المطبّعة Scalar Penalty & Normalized Fitness:** بنحسبهم في خصائص `scalar_penalty` و `normalized_fitness` جوا `FitnessEvaluation` عشان الرسومات البيانية Convergence Plots:

<div dir="ltr">

$$\text{Penalty}(X) = 100 \cdot \text{Hard}(X) + \text{Soft}(X), \qquad F(X) = \frac{1}{1 + \text{Penalty}(X)} \in (0, 1]$$

</div>

### د. بناء `clashing_indices` و `soft_issue_indices` و `constraint_details`

- **مجموعة `clashing_indices`:** نوعها `frozenset[int]` وبتجمع فهارس الجينات اللي داخلة في أي تعارض صلب H1 أو H2 أو H3. دي مهمتها في المرحلة الثالثة إنها توجّه خوارزمية `TwoPhaseLocalSearch` في Phase 1 Repair مباشرة ناحية الجينات البايظة بدل البحث العشوائي.
- **مجموعة `soft_issue_indices`:** نوعها `frozenset[int]` وبتجمع فهارس الجينات اللي مسببة تداخل اختياري S1 أو أيام فيها فجوات للطلاب S2، وبتستغلها المرحلة التانية من البحث المحلي Phase 2 Hill-Climbing لما يكون `Hard == 0`.
- **قائمة `constraint_details` أو `constraint_logs`:** عبارة عن `tuple` من كائنات `ConstraintDetail` مترتبة بترتيب حتمي ثابت عشان تغذي واجهة Flutter: شاشة `TimetableTab` بتطابق `Assignment.session_id` مع `ConstraintDetail.session_ids` للقيود الصلبة عشان تلوّن الحصص المتعارضة بالأحمر، وشاشة `ConstraintAnalysisTab` بتستخدم `resource_ids` عشان تعرض أسماء المحاضرين أو القاعات أو المجموعات أو المواد المتداخلة.
- **تسريع التقييم عبر `include_details=False`:** جوا حلقات التطور في GA و MA نقدر ننادي `evaluate` ومعاه `include_details=False` عشان نحسب الأرقام و `clashing_indices` بأقصى سرعة من غير ما نبني تفاصيل النصوص في كل تقييم، ولما نوصل لأفضل حل نهائي نطلب `include_details=True`.

---

## رابعًا: أهم 5 أسئلة متوقعة في المناقشة TA Defense Q&A

- **السؤال الأول: إزاي مثلتم الكروموسوم في الكود، وليه اخترتم Direct 1-Hour Session Encoding بدل تمثيل مصفوفة الجدول الكاملة؟**
  - في ملف [chromosome.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/domain/chromosome.py)، كلاس `TimetableChromosome` عبارة عن قائمة بطول ثابت $K$ هو مجموع ساعات مصفوفة المتطلبات $M$ اللي بتتحول إلى جلسات `SessionUnit` جوا `TimetableProblem.__init__` في ملف [problem.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/domain/problem.py). كل جين هو 3-tuple `(day_idx, slot_idx, room_idx)`. التمثيل ده بيضمن بالبناء By Construction تنفيذ كل ساعات المصفوفة، وعدم فقدان أو تكرار أي حصة، والالتزام بأوقات العمل، فبيلغي 5 قيود صلبة ويصغر مساحة البحث.

- **السؤال الثاني: إزاي بتضمنوا إن مفيش أي بيانات ثابتة Hardcoded Data وإن النظام بيشتغل على أي بيانات كلية مختلفة؟**
  - طبقة `backend/app/domain/` كلها خالية من أي أسماء مواد أو محاضرين أو قاعات أو أيام ثابتة. كلاس `TimetableProblem` في ملف [problem.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/domain/problem.py) بيبني المشكلة ديناميكيًا عبر `from_dict` من أي JSON يحتوي `courses` و `lecturers` و `rooms` و `student_groups` و `elective_pairs` و `requirements_matrix` و `working_schedule` بأيامها وساعاتها، وبيولد الجلسات `S1..SK` تلقائيًا.

- **السؤال الثالث: ليه استخدمتم المقارنة المعجمية Lexicographic `(Hard, Soft)` بدل الاكتفاء بمعادلة مجموع موزونة زي `100 * Hard + Soft`؟**
  - في دوال `FitnessEvaluation.is_better_than` و `compare_fitness` في ملف [fitness.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/domain/fitness.py)، المقارنة بتحط أولوية مطلقة للقيود الصلبة. لأن لو قارنا بمعادلة وزن خطي بـ 100 فقط، حل غير صالح فيه `Hard = 1, Soft = 0` هياخد عقوبة 100 ويغلب حل مقبول فيه `Hard = 0, Soft = 200`، وده غلط. المقارنة المعجمية بتضمن إن `(0, 200)` يغلب `(1, 0)` دايمًا، بينما بنستخدم `Penalty(X)` و `F(X)` للرسومات البيانية فقط.

- **السؤال الرابع: اشرح بالتفصيل إزاي الكود بيحسب H1 و H2 و H3 و S1 و S2؟**
  - كلهم بيتحسبوا في لفة واحدة داخل `FitnessEvaluator.evaluate` في ملف [fitness.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/domain/fitness.py): في القيود الصلبة بنجمع الجينات المتزامنة لكل محاضر H1 أو قاعة H2 أو مجموعة طلابية H3 ولكل تصادم بعدد $n > 1$ بنضيف `n - 1`، وفي S1 بنفحص تزامن أزواج المواد الاختيارية بوزن 5، وفي S2 بنحسب عدد ساعات الفراغ بين أول وآخر حصة لكل مجموعة في اليوم بوزن 1 عبر المعادلة `(max_slot - min_slot + 1) - len(occupied_slots)`.

- **السؤال الخامس: إزاي مخرجات `FitnessEvaluator` بتفيد البحث المحلي في MA وواجهة Flutter؟**
  - دالة `evaluate` بترجع كائن `FitnessEvaluation` فيه ثلاث حاجات أساسية: أولًا `clashing_indices` و `soft_issue_indices` اللي بيستخدمهم `TwoPhaseLocalSearch` في المرحلة الثالثة لتصليح الجينات المتسببة في المشاكل مباشرة؛ ثانيًا `breakdown.to_dict` و `fitness_dict` المطابقين لعقد الـ OpenAPI؛ وثالثًا `constraint_details` أو `constraint_logs` اللي فيهم `session_ids` المطابقة لـ `ScheduledAssignment.session_id` عشان واجهة Flutter تلوّن الحصص المتعارضة بالأحمر وتعرض جدول تحليل القيود.

</div>
