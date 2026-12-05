<div dir="rtl" lang="ar">

# دليل المذاكرة والمناقشة — المرحلة الثالثة: البحث المحلي ثنائي الطور والخوارزمية الميمية Memetic Algorithm

الهدف من الملف ده إننا نذاكر سوا الفرق العلمي والبرمجي بين الخوارزمية الجينية GA والخوارزمية الميمية Memetic Algorithm جوا ملفات [local_search.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/local_search.py) و [memetic_algorithm.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/memetic_algorithm.py)، ونفهم إزاي `TwoPhaseLocalSearch` بتصلح التعارضات الصلبة وتقلل العقوبات المرنة بسرعة عالية وبميزانية تقييم عادلة قبل مناقشة المشروع TA Defense.

---

## أولًا: ليه الخوارزمية الميمية MA أقوى من GA القياسية في جدولة الكلية؟

الخوارزمية الجينية القياسية GA ممتازة في الاستكشاف العالمي Global Exploration لأن الـ Crossover و الـ Mutation بيقلبوا مساحات كبيرة من الحلول، لكن نقطة ضعفها إن الطفرة العشوائية ممكن تاخد عشرات الأجيال عشان تصادف وتصلّح تعارض محاضر واحد أو تشيل فجوة انتظار واحدة في جدول شبه كامل.

أما الخوارزمية الميمية Memetic Algorithm فبتجمع بين ميزتين مع بعض:

<div dir="ltr">

$$\text{MA} = \text{Global GA Exploration} + \text{Local Search Exploitation (Individual Learning)}$$

</div>

- **الاستكشاف العالمي عبر GA:** في كل جيل بتختار الآباء بـ `TournamentSelection` وتعمل `UniformCrossover` و `RandomSlotRoomMutation` عشان تستكشف مناطق جديدة في فضاء الحلول ومتعلقش في Local Optimum.
- **الاستغلال المحلي عبر `TwoPhaseLocalSearch`:** بعد ما الجيل يترتب، بنطبق تعلم فردي Individual Learning على أفضل الحلول في الجيل عشان نصلّح الجينات البايظة مباشرة ونحسّن جودة الجدول قبل الجيل الجاي.
- **النتيجة العملية:** MA بتوصل لصفر تعارضات صلبة `Hard(X) == 0` في أجيال أقل بكتير من GA، وبتنزل العقوبة المرنة `Soft(X)` لمستويات أقل بفضل البحث الموجّه.

### خريطة تشغيل MemeticAlgorithm في الكود

<div dir="ltr">

```mermaid
flowchart LR
    GA_LOOP["GeneticAlgorithm.run(): Selection -> Crossover -> Mutation -> Sort"] --> HOOK["MemeticAlgorithm._post_generation_hook()"]
    HOOK -->|"Top 15% Elites (ls_elite_ratio=0.15)"| LS["TwoPhaseLocalSearch.improve()"]
    LS -->|"Hard(X) > 0"| P1["Phase 1: Conflict-Guided Repair (clashing_indices, delta_hard < 0)"]
    P1 -->|"Hard(X) == 0 & steps left"| P2["Phase 2: Soft Hill-Climbing (soft_issue_indices, delta_hard == 0 & delta_soft < 0)"]
    LS -->|"Hard(X) == 0"| P2
    P2 --> BUDGET["Charge evals_used -> self._evaluations_used <= evaluation_budget"]
    P1 --> BUDGET
    BUDGET --> NEXT["Re-sort Population -> Record History -> Next Generation"]
```

</div>

---

## ثانيًا: شرح تفصيلي لـ `TwoPhaseLocalSearch` في ملف `local_search.py`

### 1. جداول الإشغال التزايدية `_OccupancyState` وحساب التغير في وقت O(1)

لو كل محاولة نقل جين في البحث المحلي كنا بنعيد تقييم الكروموسوم بالكامل من الصفر $O(K)$، كان الـ MA هيبقى بطيء جدًا على `sample_large.json`. عشان كده بنينا كلاس داخلي اسمه `_OccupancyState` في [local_search.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/local_search.py):

- في بداية `improve` بنبني 5 جداول عدّادات سريعة مرة واحدة فقط في $O(K)$: عداد المحاضرين `lecturer_counts`، عداد القاعات `room_counts`، عداد المجموعات `group_counts`، عداد المواد في كل فترة `slot_course_counts`، وعداد فترات كل مجموعة يوميًا `group_day_slot_counts`.
- لما نجرب ننقل جين `gene_idx` من `(old_day, old_slot, old_room)` إلى `(new_day, new_slot, new_room)`، دالة `delta_move` بتحسب التغير الدقيق `(delta_hard, delta_elective, delta_gaps, delta_soft)` في وقت شبه ثابت $O(1)$ من غير ما تعيد فحص بقية الجينات:
  - لو الخانة القديمة كان فيها `count >= 2` فتركها بيقلل التعارض بـ `-1`، ولو الخانة الجديدة فيها `count >= 1` فدخولها بيزود التعارض بـ `+1`.
  - لو اليوم والوقت ماتغيروش يعني غيرنا القاعة فقط، `delta_move` بتحسب فرق القاعة فقط وتصفّر باقي الفروق تلقائيًا.
- ولو قررنا نقبل الحركة، دالة `apply_move` بتحدّث الجين والخمس جداول والقيم الجارية `hard_violations` و `soft_penalty` في $O(1)$.

### 2. الطور الأول Phase 1 — إصلاح التعارضات الموجّه Conflict-Guided Repair

بيشتغل تلقائيًا طول ما `state.hard_violations > 0` ومعانا خطوات `steps_used < local_search_steps` وميزانية متبقية:

- بنجيب قائمة الجينات المتعارضة فقط عبر `state.clashing_gene_indices()` اللي بتشمل أي جين عنده تعارض محاضر H1 أو تعارض قاعة H2 أو تعارض مجموعة طلابية H3.
- بنختار جين متعارض عشوائيًا باستخدام `rng` المعزول، ونجرب له لحد `candidate_probes` (افتراضيًا `12`) مواضع بديلة `(new_day, new_slot, new_room)`.
- بنطبق استراتيجية التحسين الأول First-Improvement: أول ما نلاقي موضع يحقق `delta_hard < 0` يعني بيقلل التعارضات الصلبة فعليًا، بنقبله فورًا بـ `apply_move` وننقل للخطوة اللي بعدها.
- وأول ما `hard_violations` توصل لـ `0`، لو لسه في خطوات متبقية وفي `soft_penalty > 0`، الخوارزمية بتكمل تلقائيًا على الطور التاني في نفس الاستدعاء.

### 3. الطور الثاني Phase 2 — تسلق التلال للقيود المرنة Elite Soft-Constraint Hill-Climbing

بيشتغل فقط لما `state.hard_violations == 0` و `state.soft_penalty > 0`:

- بنجيب الجينات المسببة لمشاكل مرنة فقط عبر `state.soft_issue_gene_indices()` اللي بترجع الجينات المتداخلة في أزواج المواد الاختيارية S1 أو الجينات الموجودة في أيام فيها فجوات للطلاب S2.
- بنجرب مواضع بديلة `(new_day, new_slot, new_room)` وبنقبل الحركة فقط لو حققت الشرط الصارم ده:

<div dir="ltr">

$$\Delta \text{Hard} = 0 \quad \land \quad \Delta \text{Soft} < 0$$

</div>

- الشرط ده بيضمن رياضيًا إن Phase 2 مستحيل تكسر الجدوى `Hard(X') == 0` تحت أي ظرف، وكل حركة مقبولة بتحسن `Soft(X)` فعليًا.

---

## ثالثًا: ليه بنطبق البحث المحلي على أفضل 15% فقط ولمدة 15 خطوة؟ وإزاي بنضمن عدالة `evaluation_budget`؟

في كلاس `MemeticAlgorithm` في [memetic_algorithm.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/memetic_algorithm.py)، عملنا override لدالة `_post_generation_hook` الموروثة من `GeneticAlgorithm`:

- **ليه `ls_elite_ratio = 0.15`؟** تطبيق البحث المحلي على 100% من السكان بيستهلك ميزانية التقييم بسرعة جدًا وبيقتل التنوع الجيني Premature Convergence، عشان كده بنطبقه فقط على أفضل `15%` من السكان في كل جيل (`elite_ls_count = max(1, round(len(population) * ls_elite_ratio))`).
- **ليه `local_search_steps = 15` (أو `config.local_search.max_attempts` من الواجهة)؟** العدد ده كافي إنه يصلّح التعارضات المباشرة ويقفل الفجوات السهلة في كل جيل من غير ما يضيع وقت طويل في خطوات غير مثمرة.
- **عدالة مقارنة GA ضد MA تحت نفس `evaluation_budget`:** كل تجربة موضع Probe جوا `TwoPhaseLocalSearch.improve` بتتعدّ كـ `1` تقييم في `evals_used`، وبعد ما `improve` ترجع، كلاس `MemeticAlgorithm` بيضيفها فورًا على `self._evaluations_used += outcome.evaluations_used` ويمرر `max_evaluations = self._remaining_budget()`. بالتالي مستحيل MA تتعدى `evaluation_budget` ولو بتقييم واحد، وده بيخلي مقارنة الـ Equal-Budget في شاشة Comparison Tab علمية وعادلة 100%.

---

## رابعًا: أهم 5 أسئلة متوقعة في المناقشة TA Defense Q&A

- **السؤال الأول: إيه الفرق المعماري بالظبط في الكود بين `genetic_algorithm.py` و `memetic_algorithm.py`؟**
  - في [memetic_algorithm.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/memetic_algorithm.py)، كلاس `MemeticAlgorithm` بيرث مباشرة من `GeneticAlgorithm` باستخدام Template Method Pattern، فبيشارك نفس حلقة التطور ونفس `Selection`/`Crossover`/`Mutation` ونفس الـ `seed`، وكل اللي بيضيفه هو تغيير `algorithm_name` إلى `"ma"` وعمل override لدالة `_post_generation_hook` لتشغيل `TwoPhaseLocalSearch` على أفضل `ls_elite_ratio` في كل جيل.

- **السؤال الثاني: إزاي بتضمنوا إن Phase 2 في البحث المحلي عمرها ما تكسر `Hard(X) == 0` وترجع تعارضات صلبة؟**
  - في دالة `TwoPhaseLocalSearch.improve` في [local_search.py](file:///d:/Material/Level-Four/First%20Semester/AI/Project/faculty-timetable-optimizer/backend/app/core/local_search.py)، حلقة Phase 2 مش بتشتغل أصلًا غير لما `state.hard_violations == 0`، وكمان شرط قبول أي حركة هو `if delta_hard == 0 and delta_soft < 0:`، فلو أي موضع مرشح هيسبب ولو تعارض محاضر أو قاعة أو مجموعة واحد (`delta_hard > 0`) بيترفض فورًا.

- **السؤال الثالث: ليه MA حققت نتائج أفضل من GA رغم إن الجيل الواحد في MA بياخد تقييمات أكتر من الجيل الواحد في GA؟**
  - لأن GA بتعتمد على الطفرة العشوائية العمياء لحل التعارضات، بينما `TwoPhaseLocalSearch` في MA بتستخدم `clashing_gene_indices()` و `soft_issue_gene_indices()` عشان تصوّب التعديل مباشرة على الجينات المسببة للمشكلة وتختبر التغير في $O(1)$ عبر `_OccupancyState.delta_move`. فحتى تحت نفس الـ `evaluation_budget` بالظبط، كل تقييم في MA بيكون أذكى وأكثر توجيهًا من تقييم عشوائي في GA.

- **السؤال الرابع: إزاي بتحسبوا تقييمات البحث المحلي عشان المقارنة مع GA تبقى عادلة؟**
  - كل موضع بديل بيتم فحصه بـ `delta_move` جوا `TwoPhaseLocalSearch.improve` بيزود العداد `evals_used += 1` ومقيد بـ `max_evaluations = self._remaining_budget()`. وبعد انتهاء البحث المحلي لفرد النخبة، `MemeticAlgorithm` بيخصم `outcome.evaluations_used` من الميزانية المشتركة `self._evaluations_used`، فالاثنين بيتنافسوا تحت نفس سقف `evaluation_budget`.

- **السؤال الخامس: ليه استخدمتم First-Improvement بدل Best-Improvement في `TwoPhaseLocalSearch`؟**
  - في مسائل الجدولة الكبيرة، استكشاف كل الجيران الممكنين لكل جين ($D \times S \times |R|$ موضع لكل جين) عشان نختار الأفضل مطلقًا Best-Improvement بيستهلك آلاف التقييمات من الـ `evaluation_budget` في خطوة واحدة. أما First-Improvement مع `candidate_probes = 12` فبتقبل أول تحسن فعلي فورًا وتوفر الميزانية لباقي الأجيال والنخبة، وده أسرع بكتير وبيحقق تقارب ممتاز في الوقت المتاح للعرض الحي.

</div>
