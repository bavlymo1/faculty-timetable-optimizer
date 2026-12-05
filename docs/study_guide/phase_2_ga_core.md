<div dir="rtl" lang="ar">

# دليل المذاكرة والمناقشة — المرحلة الثانية: محرك الخوارزمية الجينية GA Core Engine

الهدف من الملف ده إننا نذاكر سوا معمارية الخوارزمية الجينية Genetic Algorithm جوا مجلد `backend/app/core/`، ونفهم إزاي Strategy Pattern و Template Method بيفصلوا بين حلقة التطور والعمليات الوراثية، وإزاي بنضمن التحديدية الكاملة Determinism وحساب الميزانية المتساوية Equal-Budget Evaluation قبل ما ندخل في Memetic Algorithm في المرحلة التالتة.

---

## أولًا: المعمارية وتصميم Strategy Pattern جوا `backend/app/core/`

طبقة `backend/app/core/` هي الطبقة التانية Layer 2 في المعمارية الرباعية المعزولة، ومسموح ليها تستورد من طبقة النطاق `app.domain` ومكتبات بايثون القياسية فقط، وممنوع عليها تمامًا استيراد FastAPI أو Pydantic أو Starlette أو HTTPX أو أي حاجة من `services/` أو `api/`.

### خريطة العلاقات بين الكلاسات Class Architecture

<div dir="ltr">

```mermaid
flowchart LR
    BASE["base_optimizer.py: BaseOptimizer (ABC)"] --> GA["genetic_algorithm.py: GeneticAlgorithm"]
    GA -->|"Phase 3 overrides _post_generation_hook()"| MA["memetic_algorithm.py: MemeticAlgorithm (Phase 3)"]
    GA -->|"uses"| SEL["operators/selection.py: SelectionStrategy"]
    GA -->|"uses"| CROSS["operators/crossover.py: CrossoverStrategy"]
    GA -->|"uses"| MUT["operators/mutation.py: MutationStrategy"]
    SEL --> T["TournamentSelection (k=3)"]
    SEL --> R["RouletteWheelSelection"]
    CROSS --> U["UniformCrossover (pc=0.85)"]
    CROSS --> TP["TwoPointCrossover"]
    MUT --> RM["RandomSlotRoomMutation (pm=0.10)"]
    MUT --> CM["ConflictBiasedMutation"]
    BASE -->|"builds"| RES["OptimizationResult -> OpenAPI AlgorithmResult"]
```

</div>

### إزاي Strategy Pattern و Template Method بيفصلوا المكونات؟

- **فصل العمليات الوراثية عن حلقة التطور Strategy Pattern:** كلاس `GeneticAlgorithm` في ملف [genetic_algorithm.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/genetic_algorithm.py) مش بيكتب منطق الاختيار أو التزاوج أو الطفرة جواه مباشرة، لكنه بيتعامل مع ثلاث واجهات مجردة Abstract Interfaces: واجهة `SelectionStrategy` وواجهة `CrossoverStrategy` وواجهة `MutationStrategy`. ده بيخلينا نقدر نبدل بين `TournamentSelection` و `RouletteWheelSelection` أو بين `UniformCrossover` و `TwoPointCrossover` أو بين `RandomSlotRoomMutation` و `ConflictBiasedMutation` من غير ما نغيّر سطر واحد في حلقة الـ GA نفسها.
- **توحيد الإطار العام في `BaseOptimizer`:** ملف [base_optimizer.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/base_optimizer.py) بيجمع كل الشغل المشترك بين أي خوارزمية تحسين: التحقق من المعاملات، إدارة عداد التقييمات `_evaluations_used`، فحص الإلغاء التعاوني `should_cancel`، إرسال التحديثات اللحظية `ProgressSnapshot` لواجهة Flutter، وبناء النتيجة النهائية `OptimizationResult` المطابقة لعقد OpenAPI.
- **نقطة التوسع للمرحلة التالتة Template Method Hook:** جوا `GeneticAlgorithm` في دالة محمية اسمها `_post_generation_hook` بترجع الـ `population` زي ما هي في الـ GA القياسية، ولما نيجي في المرحلة التالتة نكتب `MemeticAlgorithm` هترث من `GeneticAlgorithm` وتعمل override للدالة دي فقط عشان تطبق `TwoPhaseLocalSearch` على النخبة بدون تكرار كود التطور كله.

---

## ثانيًا: ليه بنستخدم `random.Random(seed)` المعزول بدل `random` العام؟

في بايثون، استدعاء دوال زي `random.randint` أو `random.random` مباشرة من الموديول العام `random` بيعدّل حالة مولد أرقام عشوائية عالمي مشترك على مستوى البرنامج كله Global State.

- **مشكلة المولد العالمي في الـ Backend:** لو عندنا سيرفر FastAPI أو اختبارات متوازية أو مقارنة Compare Mode بتشغل GA وبعدها MA بنفس الـ `seed`، أي كود خارجي أو Thread تاني ينادي `random` هيبوظ تسلسل الأرقام العشوائية وتضيع قابلية التكرار Reproducibility.
- **الحل الهندسي في `BaseOptimizer`:** كل نسخة من `GeneticAlgorithm` أو `MemeticAlgorithm` بتنشئ كائن خاص ومعزول جواها عبر `self.rng = random.Random(seed)` وبتعيد ضبطه في بداية كل تشغيل عبر `_reset_run_state()`.
- **تمرير `rng` للعمليات الوراثية:** دوال `select` و `crossover` و `mutate` وكمان `TimetableChromosome.random` كلهم بياخدوا `rng` كمعامل صريح، فلو شغلنا الخوارزمية مرتين بنفس الـ `seed` وبنفس المدخلات بنضمن 100% تطابق تام في الكروموسومات، سجل الأجيال `history`، والنتيجة النهائية.

---

## ثالثًا: خطوات الجيل الواحد في الخوارزمية الجينية GA Lifecycle

في دالة `GeneticAlgorithm.run` في ملف [genetic_algorithm.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/genetic_algorithm.py)، الخوارزمية بتمشي بالترتيب الدقيق ده:

### 1. التهيئة الأولية Initialization — الجيل رقم 0

- في البداية بنعمل `_reset_run_state()` عشان نصفر العداد `_evaluations_used` ونعيد تهيئة `self.rng`.
- بنولد عشوائيًا عدد `population_size` (الافتراضي 80) من الكروموسومات عبر `TimetableChromosome.random(self.problem, self.rng)`، وقبل كل تقييم بنتأكد إن الميزانية `evaluation_budget` مخلصتش وإن المستخدم مطلبش إلغاء `_is_cancelled()`.
- كل كروموسوم بيتقيم عبر `_evaluate_candidate(chrom, include_details=False)` اللي بيزود `_evaluations_used` بـ `1` ويحسب `(hard_violations, soft_penalty)` بسرعة بدون بناء نصوص السجلات التفصيلية أثناء البحث.
- بنرتب الجيل تصاعديًا حسب `fitness_tuple` وبنسجل أول نقطة في `history` برقم `generation = 0`.

### 2. الحفاظ على النخبة Elitism

- في بداية كل جيل جديد من `1` إلى `max_generations`، بننسخ أفضل `elite_count` أفراد (الافتراضي `2`) كما هما عبر `clone()` إلى الجيل الجديد من غير إعادة تقييم.
- الفايدة الرياضية هنا هي إن أفضل قيمة ملاءمة في السكان مستحيل تسوء أبدًا من جيل للتاني، وده بيضمن منحنى تقارب تنازلي رتيب Monotonic Non-Degrading Convergence.

### 3. اختيار الآباء Tournament Selection

- في ملف [selection.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/operators/selection.py)، كلاس `TournamentSelection` بياخد حجم بطولة `k = 3` افتراضيًا.
- في كل مرة عايزين نختار أب، بنسحب `k` أفراد عشوائيًا بدون تكرار من السكان via `rng.sample`، ونختار صاحب أقل `fitness_tuple` يعني أقل `(Hard, Soft)` بالمقارنة المعجمية.
- وكمان وفرنا استراتيجية بديلة هي `RouletteWheelSelection` اللي بتوزن الاحتمالات باستخدام `normalized_fitness` المحسوبة من `1 / (1 + 100 * Hard + Soft)`.

### 4. التزاوج Crossover

- في ملف [crossover.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/operators/crossover.py)، الوضع الافتراضي هو `UniformCrossover` باحتمال تزاوج `pc = 0.85`.
- لو رقم عشوائي طلع أقل من `0.85`، بنعدي على كل جين $k$ ونبدل الجين ده بين الأبوين باحتمال `0.5` لتكوين طفلين جديدين؛ ولو مطلعش، بننسخ الأبوين زي ما هما.
- وكمان وفرنا استراتيجية بديلة هي `TwoPointCrossover` اللي بتبدل مقطع متصل `[p1:p2]` بين نقطتي قطع عشوائيتين.

### 5. الطفرة Mutation

- في ملف [mutation.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/operators/mutation.py)، الوضع الافتراضي هو `RandomSlotRoomMutation` باحتمال طفرة `pm = 0.10` لكل جين.
- لكل جين، باحتمال `0.10` بنختار يوم عشوائي وساعة عشوائية وقاعة عشوائية جديدة جوا حدود المشكلة عشان نحافظ على التنوع الجيني Diversity ونهرب من Local Optima.
- وكمان وفرنا استراتيجية `ConflictBiasedMutation` اللي بتستفيد من `clashing_indices` للآباء عشان تزود احتمال الطفرة على الجينات المتصادمة وتقللها على الجينات السليمة.

### 6. التقييم، تسجيل التاريخ، وشروط التوقف Stopping Criteria

- كل طفل جديد بيتقيم عبر `_evaluate_candidate` ويتخصم من `evaluation_budget`.
- في نهاية كل جيل بنحدث `best`، وبنضيف `GenerationRecord` في `history`، وبننادي `_emit_progress` لو الـ Service باعتة Callback للـ Polling.
- الخوارزمية بتتوقف فورًا وترجع قيمة `StopReason` المطابقة لعقد OpenAPI عند تحقق أي شرط من الأربعة دول بالترتيب:
  - **أولًا الإلغاء `cancelled`:** لو دالة `should_cancel()` رجعت `True`، بنوقف فورًا ونرجع أحسن جدول وصلناله لحد اللحظة دي.
  - **ثانيًا الحل المثالي `optimal`:** لو وصلنا لجدول عنده `hard_violations == 0` و `soft_penalty == 0`، مفيش أحسن من كده فبنقف فورًا.
  - **ثالثًا نفاد الميزانية `evaluation_budget`:** لو `fitness_evaluations` وصل للحد الأقصى المسموح، بنوقف فورًا وده اللي بيضمن العدالة التامة Equal-Budget Comparison بين GA و MA.
  - **رابعًا نهاية الأجيال `max_generations`:** لو خلصنا كل الأجيال المطلوبة بنرجع `max_generations`.
- وفي النهاية خالص، دالة `_build_result` بتعمل تقييم واحد نهائي لأفضل كروموسوم مع `include_details=True` عشان تبني `constraint_details` الكاملة وتفك تشفير `assignments` من غير ما تزود عداد البحث.

---

## رابعًا: أهم 5 أسئلة متوقعة في المناقشة TA Defense Q&A

- **السؤال الأول: ليه طبقتوا Strategy Pattern في `backend/app/core/operators/` وماكتبتوش الـ Crossover والـ Mutation جوا `genetic_algorithm.py` مباشرة؟**
  - فصل المشغلين Operator Strategies في [selection.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/operators/selection.py) و [crossover.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/operators/crossover.py) و [mutation.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/operators/mutation.py) بيحقق مبدأ Open/Closed Principle، يعني نقدر نقارن بين `UniformCrossover` و `TwoPointCrossover` أو بين `RandomSlotRoomMutation` و `ConflictBiasedMutation` بمجرد حقنهم في `GeneticAlgorithm.__init__` من غير تعديل حلقة الخوارزمية الأساسية، وكمان ده بيسهّل إن `MemeticAlgorithm` تشارك نفس المشغلين بالضبط في المرحلة التالتة.

- **السؤال الثاني: إزاي بتضمنوا إن مقارنة Compare Mode بين GA و MA عادلة 100%؟**
  - أولًا الاتنين بيبدأوا بنفس الـ `seed` جوا `self.rng = random.Random(seed)` في [base_optimizer.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/base_optimizer.py)، فبياخدوا نفس الجيل الابتدائي العشوائي بالضبط. ثانيًا الاتنين بيحسبوا كل تقييم دالة ملاءمة عبر `_evaluate_candidate` ضد نفس الـ `evaluation_budget` (بما فيها تقييمات البحث المحلي في MA)، فمش مسموح لـ MA تاخد تقييمات مجانية زيادة.

- **السؤال الثالث: ليه اخترتم Tournament Selection بحجم `k = 3` بدل Roulette Wheel كخيار افتراضي؟**
  - في [selection.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/operators/selection.py)، `TournamentSelection` بتشتغل مباشرة على المقارنة المعجمية `(Hard, Soft)` من غير ما تحتاج تحويل الملاءمة لرقم قياسي واحد، وكمان بتحافظ على توازن ممتاز بين ضغط الاختيار Selection Pressure والتنوع الجيني عكس Roulette Wheel اللي ممكن تنهار لما الفجوة بين `Hard` و `Soft` تكون كبيرة، ومع ذلك وفرنا `RouletteWheelSelection` كخيار تاني للتجارب.

- **السؤال الرابع: إيه فايدة `elite_count = 2` وهل النخبة بتستهلك من ميزانية التقييم `evaluation_budget`؟**
  - في [genetic_algorithm.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/genetic_algorithm.py)، في بداية كل جيل بننسخ أفضل فردين بالـ `clone()` ومعاهم تقييمهم المحفوظ `evaluation` مباشرة للجيل الجاي من غير استدعاء `_evaluate_candidate` تاني، وده بيضمن عدم تدهور أفضل حل عبر الأجيال وفي نفس الوقت مبيصرفش أي تقييمات مهدرة من الـ `evaluation_budget`.

- **السؤال الخامس: إزاي الخوارزمية بتتعامل مع الإلغاء من واجهة المستخدم أو نفاد الميزانية في نص الجيل؟**
  - جوا حلقة التكاثر في `GeneticAlgorithm.run` بنفحص `_is_cancelled()` و `_remaining_budget() <= 0` قبل كل تقييم طفل جديد. لو حصل إلغاء أو خلصت الميزانية في نص الجيل، الحلقة بتقف فورًا من غير ما تتعدى `evaluation_budget` ولو بتقييم واحد، وبترتب اللي اتقيم مع النخبة، وتسجل النقطة في `history`، وترجع `OptimizationResult` صالح بالكامل فيه `StopReason.CANCELLED` أو `StopReason.EVALUATION_BUDGET`.

</div>
