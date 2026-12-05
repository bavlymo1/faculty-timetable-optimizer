# Master Execution Plan — Project 23: Faculty Timetable Scheduling Solver (GA & MA)

**Course:** AI310 / CS361 — Artificial Intelligence (Fall 2026)

**Team:** Eslam (Backend, AI Core & Experiments) & Bahy (Flutter Web UI, Diagrams & Report) + AI Coding Agents

**Timeline:** 7 Days (Contract-First Parallel Sprint)

**Architecture:** Clean Modular Architecture (FastAPI Python Backend + Stitch-Aligned Flutter Web Frontend — Single-Server Delivery)

## 1. Executive Summary & Core Architectural Decisions

This execution plan is engineered to strike the optimal balance between **software engineering and scientific rigor** required for an Artificial Intelligence course, and **strict alignment with the Project 23 specification (page 38) and Teaching Assistant (TA) guidelines** within a 7-day sprint, fully synchronized between the Backend and the **Google Stitch** UI design:

| Dimension | Adopted Decision | Benefit for the Project & Defense | 
| ----- | ----- | ----- | 
| **1. Architecture** | Clean Modular Architecture (4 Layers + Strategy Pattern) | Complete decoupling between the AI engine (`core/`), domain (`domain/`), application services (`services/`), and API (`api/`); prevents AI coding agents from causing regressions and yields a strong Class & Architecture Diagram for the report. | 
| **2. Domain Scope** | Aligned Extended Faculty Model (Courses, Lecturers, Rooms, Student Groups, Elective Pairs, Requirements Matrix) | Matches the project specification verbatim (*"so that a student may take as many suitable combinations of courses as possible"*) while eliminating unnecessary complexity not requested by the TA. | 
| **3. Input Strategy** | Hybrid Input (Manual Matrix Editor + JSON Import/Export + Lightweight Scenario Generator) | Satisfies the TA's dynamic input requirement 100% (no hardcoded static data) and protects you during the live defense when asked to test larger instances immediately. | 
| **4. Tech Stack & Delivery** | FastAPI (Python 3.11+) + Flutter Web (Stitch Design System) $\rightarrow$ Single-Server Build + `run_demo.bat` (+ Optional `Dockerfile`) | Fast development with Hot Reload throughout the week, and 1-click single-server execution on `localhost:8000` during the defense with zero CORS issues, no dual-server hassle, and no heavy Flutter Docker builds. | 
| **5. MA Local Search** | Two-Phase Local Search (Phase 1: Conflict-Guided Repair + Phase 2: Elite Soft Hill-Climbing) | Rapidly eliminates hard clashes first, then refines soft penalties (elective overlaps and student daily gaps) to scientifically showcase MA's superiority over GA in plots and tables. | 
| **6. Team Workflow** | Contract-First Parallel Workflow (AI-Agent-Native) | **Eslam** leads the Backend, AI Core, and Benchmarking; **Bahy** leads the Flutter Web UI (from Stitch), Diagrams, and Report Assembly—working in parallel from Day 1. | 

## 2. Stitch vs. Original Plan vs. TA Requirements (Audit & Reconciliation)

Before writing a single line of code, a complete scope audit was performed comparing the **Stitch UI**, the **Initial Plan**, and the **TA Requirements** to strip out unrequested overhead and align both sides seamlessly:

### 2.1 Required Modifications to the Stitch Design (for Bahy before implementation)

| Element in Current Stitch Prototype | Decision | Rationale (TA Alignment & 7-Day Scope) | 
| ----- | ----- | ----- | 
| **1. Lecturer Weekly Availability Grid (`Open/Blocked Grid`)** | **Remove** | Not requested in the project description or TA FAQ; doubles UI and Local Search complexity without adding grading value. | 
| **2. Multi-Hour Session Splitting (`2h+2h / 2h+1h`) & `30/60 min` Slots** | **Remove** | The project description specifies *"integer elements representing the number of hours"*. Adopting a fixed **1 hour = 1 slot** rule simplifies grid rendering in Flutter and makes chromosome encoding and local search significantly faster and cleaner. | 
| **3. Standalone `Departments` CRUD Table** | **Simplify** | Instead of a separate management table, keep `Department` as a simple text/dropdown attribute inside each Course and Lecturer entry. | 
| **4. List of `8 Hard Constraints` in Constraint Analysis** | **Simplify** | Five of those rules are structurally impossible under our Direct Session Encoding. Display only the **3 actual Hard Constraints** + **2 Soft Constraints** + the `Constraint Details Log` table. | 
| **5. `Fitness Evaluation Budget` + Axis Toggle (`By Generations / By Evaluations`)** | **Simplify** | Use **`Max Generations`** as the primary stopping criterion (matching course lectures), keep `Fitness Evaluations Used` as a metric row in the comparison table, and plot convergence directly over Generations (`Hard Violations` & `Soft Penalty`) alongside Time and Quality bars. | 
| **6. Consolidate 6 Tabs in `Problem Setup` + Add `Generate Scenario`** | **Enhance** | Merge into **4 clean tabs**: (1) `Courses, Lecturers & Rooms`, (2) `Student Groups & Electives`, (3) `Course Requirements Matrix`, (4) `Working Days & Slots`—and add a **`Generate Scenario`** button next to `Import/Export JSON`, `Load Sample`, and `Clear`. | 

### 2.2 Required Modifications to the Initial Plan (for Eslam in the Backend)

| Element in Initial Plan | Decision | Rationale (Stitch & TA Alignment) | 
| ----- | ----- | ----- | 
| **1. Room Capacity & Lab/Lecture Type (`Capacity` & `Type`)** | **Remove** | Absent in Stitch and not required by Project 23; keeping Classrooms as `(id, name)` maintains 1:1 parity with the Stitch interface. | 
| **2. Four Complex Soft Constraints (**$S_1 \dots S_4$**)** | **Adopt Stitch Formula** | Use Stitch's cleaner, spec-aligned formulation: **Conflicting Elective Pairs (weight** $5$**)** + **Student Group Daily Idle Gaps (weight** $1$**)**, while returning a structured `Constraint Details Log` for the `Constraint Analysis` screen. | 
| **3. CSV Import (`import-csv`)** | **Remove** | Relying on **JSON Import/Export** (matching Stitch) + **Scenario Generator** + **Manual Matrix Editor** fulfills the Hybrid Input requirement cleanly without wasting time on CSV parsers. | 
| **4. Lexicographic Tuple Fitness `(Hard, Soft)`** | **Adopt from Stitch** | Lexicographic comparison `(hard_violations, soft_penalty)` paired with a scalar `Total Penalty` for plotting is cleaner and scientifically stronger for both GA and MA. | 

## 3. System Architecture & Repository Structure

### 3.1 High-Level Architecture Diagram (Mermaid)

*(Copy directly into Mermaid Live to export a high-resolution architecture diagram for the report)*

```
flowchart LR
    subgraph Client [Flutter Web GUI - Stitch Design System]
        UI_Setup[Screen 1: Problem Setup\n4 Tabs + Matrix + JSON + Generator]
        UI_Opt[Screen 2: Optimize\nGA / MA / Compare + Hyperparameters]
        UI_Res[Screen 3: Results\nTimetable Grid + Constraints + Comparison]
    end

    subgraph API [FastAPI Backend Layer - Single Server :8000]
        Router[REST Endpoints + OpenAPI Spec]
        Static[StaticFiles Mount: frontend/build/web]
        Jobs[In-Memory Job Manager & Progress Store]
    end

    subgraph Services [Application Services Layer]
        ExpSvc[Runner & Comparison Service]
        GenSvc[Solvable Scenario Generator]
        PlotSvc[Matplotlib High-Res Plot Exporter]
    end

    subgraph Core [AI Core Engine - Pure Python / Strategy Pattern]
        Base[Abstract BaseOptimizer]
        Ops[Operators: Selection / Crossover / Mutation]
        GA[GeneticAlgorithm]
        MA[MemeticAlgorithm]
        LS[TwoPhaseLocalSearch]
        Base --> GA
        Base --> MA
        GA & MA --> Ops
        MA --> LS
    end

    subgraph Domain [Domain & Constraints Layer]
        Models[Domain Entities & Problem Definition]
        Chrom[TimetableChromosome]
        Fitness[Hard & Soft Fitness Evaluator + Violation Logs]
    end

    UI_Setup & UI_Opt --> Router
    Router --> Jobs
    Router --> GenSvc
    Jobs --> ExpSvc
    ExpSvc --> GA & MA
    ExpSvc --> PlotSvc
    GA & MA --> Fitness
    Fitness --> Models & Chrom
    Jobs --> UI_Res

```

### 3.2 Monorepo Folder Structure

```
faculty-timetable-ai/
├── AGENTS.md                        # Strict architectural rules for AI Coding Agents (Cursor / Windsurf / Copilot)
├── README.md                        # Quick-start instructions (Development + Demo Mode)
├── run_demo.bat                     # 1-click defense demo launcher (runs FastAPI + Flutter Web on :8000)
├── Dockerfile                       # (Optional) Lightweight Python image copying backend/ and frontend/build/web/
│
├── shared/
│   ├── openapi_contract.yaml        # Frozen Day-1 API contract (Contract-First)
│   └── mock_payloads/               # Standard JSON instances for testing, Import JSON, and parallel Flutter dev
│       ├── sample_small.json        # 4 courses, 5 lecturers, 3 rooms (matches Stitch default sample)
│       ├── sample_medium.json       # 12 courses, 8 lecturers, 5 rooms, 4 student groups
│       ├── sample_large.json        # 25 courses, 15 lecturers, 8 rooms, 6 student groups (Stress Test)
│       └── mock_compare_result.json # Full mock comparison payload so Bahy can build Results UI in parallel
│
├── backend/                         # Owned by Eslam (Python 3.11+)
│   ├── requirements.txt             # fastapi, uvicorn, pydantic, numpy, matplotlib, pytest, httpx
│   ├── app/
│   │   ├── main.py                  # FastAPI entrypoint + CORS + StaticFiles mounting frontend/build/web
│   │   │
│   │   ├── domain/                  # Layer 1: Problem Models & Constraints (Pure Python — Zero FastAPI imports)
│   │   │   ├── entities.py          # Course, Lecturer, Classroom, StudentGroup, ElectivePair, SessionUnit
│   │   │   ├── problem.py           # TimetableProblem (including Course Requirements Matrix & WorkingSchedule)
│   │   │   ├── chromosome.py        # TimetableChromosome encoding, clone, & session decoding
│   │   │   └── fitness.py           # 3 Hard + 2 Soft Evaluator + Clashing Indices + Constraint Details Log
│   │   │
│   │   ├── core/                    # Layer 2: AI Optimization Algorithms (Strategy Pattern)
│   │   │   ├── base_optimizer.py    # Abstract BaseOptimizer + GenerationRecord + OptimizationResult
│   │   │   ├── operators/
│   │   │   │   ├── selection.py     # TournamentSelection (k=3), RouletteWheelSelection
│   │   │   │   ├── crossover.py     # UniformCrossover, TwoPointCrossover
│   │   │   │   └── mutation.py      # RandomSlotRoomMutation, ConflictBiasedMutation
│   │   │   ├── local_search.py      # TwoPhaseLocalSearch (Phase 1 Repair + Phase 2 Soft Hill-Climbing)
│   │   │   ├── genetic_algorithm.py # Standard GA implementation
│   │   │   └── memetic_algorithm.py # Hybrid MA (GA + TwoPhaseLocalSearch)
│   │   │
│   │   ├── services/                # Layer 3: Application Logic & Benchmarking
│   │   │   ├── scenario_generator.py # Solvable scenario generator (Small / Medium / Large / Custom)
│   │   │   ├── validator.py         # Pre-run feasibility sanity checks
│   │   │   ├── runner_service.py    # Executes standalone GA, standalone MA, or fair Compare Both (same seed)
│   │   │   ├── job_manager.py       # Background execution + live progress polling store
│   │   │   └── plot_exporter.py     # Generates high-res Matplotlib plots (300 DPI PNG) for the report
│   │   │
│   │   └── api/                     # Layer 4: FastAPI Routes & Pydantic v2 Schemas
│   │       ├── schemas.py           # Request / Response models aligned with shared/openapi_contract.yaml
│   │       └── routes/
│   │           ├── scenarios.py     # POST /api/v1/scenarios/generate, /validate, GET /sample
│   │           └── optimize.py      # POST /api/v1/optimize/{ga|ma|compare}, GET /jobs/{id}, /export-plots
│   │
│   ├── experiments/                 # Standalone script for academic benchmarking (Multiple Seeds)
│   │   └── run_benchmarks.py        # Runs 5–10 seeds per scenario, computes mean ± std, exports 300 DPI plots
│   └── tests/                       # Pytest Suite (Unit + Integration)
│       ├── test_fitness.py
│       ├── test_ga.py
│       ├── test_ma.py
│       └── test_api.py
│
├── frontend/                        # Owned by Bahy (Flutter Web following Stitch Design System)
│   ├── pubspec.yaml                 # http / dio, file_picker, fl_chart, google_fonts
│   └── lib/
│       ├── main.dart                # App Shell + Persistent Sidebar (Problem Setup / Optimize / Results)
│       ├── core/
│       │   ├── theme.dart           # Stitch Design Tokens (#1E3A5F Primary, #0F766E Accent, Inter + JetBrains Mono)
│       │   └── api_client.dart      # HTTP Client (relative '' base URL in prod build, localhost:8000 in dev)
│       ├── models/                  # Dart Models matching openapi_contract.yaml 100%
│       ├── state/                   # AppState (ChangeNotifier / Riverpod) managing Problem + Job + Results
│       └── features/
│           ├── problem_setup/       # Screen 1: Summary Strip + 4 Tabs + Import/Export JSON + Generator + Load Sample
│           ├── optimize_config/     # Screen 2: Mode Cards (GA / MA / Compare) + Hyperparameters + Live Processing State
│           └── results/             # Screen 3 (3 Internal Tabs):
│               ├── timetable_tab.dart    # Weekly Grid + Filters (Group/Lecturer/Room/Algo) + Red Conflict Cards
│               ├── constraints_tab.dart  # Feasibility Banner + 3 Hard + 2 Soft + Constraint Details Log Table
│               └── comparison_tab.dart   # GA vs MA Metrics Table + Convergence Charts (fl_chart) + Time/Quality Bars
│
└── docs/                            # Report Assets, Diagrams & Results
    ├── diagrams/                    # Use-Case, Architecture/Class Diagram, GA Flowchart, MA Flowchart
    ├── plots/                       # 300 DPI Matplotlib figures exported by experiments/run_benchmarks.py
    └── report_draft.md              # Full report draft ready for final formatting and printing (Hard Copy)

```

## 4. Mathematical & Algorithmic Design (Stitch-Aligned Extended Model)

This section serves as the direct blueprint for implementing `domain/` and `core/`, as well as writing **Section 3 (Applied Algorithms)** of the final report.

### 4.1 Problem Definition & Course Requirements Matrix

The Faculty Timetable Scheduling Problem is formally defined by:

* A set of courses $C = \{c_1, \dots, c_{|C|}\}$ (each with a code, name, and department label).

* A set of lecturers $L = \{l_1, \dots, l_{|L|}\}$ (each with an ID, name, and department label).

* A set of classrooms $R = \{r_1, \dots, r_{|R|}\}$ (each with an ID and name).

* A set of fixed student groups $G = \{g_1, \dots, g_{|G|}\}$, where each group $g \in G$ has a set of mandatory courses $C_{\text{mand}}(g) \subseteq C$.

* A set of non-overlapping elective course pairs $P_{\text{elec}} = \{(c_a, c_b)\}$ that should ideally not be scheduled simultaneously so students can freely combine courses across departments.

* A weekly working schedule consisting of $D$ working days (e.g., Sunday–Thursday) and $S$ 1-hour slots per day (e.g., 6 or 8 slots), yielding $T = D \times S$ total weekly time slots.

* **Course Requirements Matrix (**$M$**):** An integer matrix of dimensions $|L| \times |C|$ where $M_{i,j} \in \mathbb{Z}_{\ge 0}$ specifies the required number of weekly teaching hours that lecturer $l_i$ teaches course $c_j$.

### 4.2 Chromosome Representation (Direct 1-Hour Session Encoding)

We flatten the matrix $M$ into a fixed-length list of atomic 1-hour teaching sessions (Unit Sessions) of length $K = \sum_{i,j} M_{i,j}$. Each session $e_k$ permanently carries its lecturer $l(e_k)$, course $c(e_k)$, and associated mandatory student groups $G(e_k)$.

A **Chromosome** $X$ is encoded as a vector of length $K$:

$$
X = \big[\text{Gene}_1, \text{Gene}_2, \dots, \text{Gene}_K\big], \qquad \text{Gene}_k = (d_k, s_k, r_k)
$$


where $d_k \in \{0, \dots, D-1\}$, $s_k \in \{0, \dots, S-1\}$, and $r_k \in \{0, \dots, |R|-1\}$.

> **Design Rationale (Crucial for Report & Defense):** This direct encoding structurally guarantees ($0$ violations by construction) that all required weekly teaching hours in $M$ are fulfilled, no sessions are missing or duplicated, and every assignment falls within valid working hours. This eliminates 5 redundant hard constraints and drastically shrinks the search space.

### 4.3 Fitness Function Formulation (Lexicographic Tuple + Scalar Cost)

#### A. Hard Constraints (Must Equal $0$ for a Feasible Timetable)

1. $H_1$ **(Lecturer Clashes):** Number of conflict occurrences where the same lecturer is assigned to more than one session in the same time slot $(d, s)$.

2. $H_2$ **(Classroom Clashes):** Number of conflict occurrences where the same classroom is booked for more than one session in the same time slot $(d, s)$.

3. $H_3$ **(Mandatory Student Group Clashes):** Number of conflict occurrences where two mandatory courses belonging to the same student group $g$ overlap in the same time slot $(d, s)$.

$$
\text{Hard}(X) = H_1(X) + H_2(X) + H_3(X)
$$

#### B. Soft Constraints (Minimize Penalty — Matches Stitch Formula)

1. $S_1$ **(Conflicting Elective Pairs — weight** $w_1 = 5$**):** Number of times an elective pair $(c_a, c_b) \in P_{\text{elec}}$ is scheduled in the same time slot $(d, s)$.

2. $S_2$ **(Student Group Daily Idle Gaps — weight** $w_2 = 1$**):** Total idle time slots occurring between the first and last scheduled session of a student group within the same day:
   

   $$
   S_2(X) = \sum_{g \in G} \sum_{d=0}^{D-1} \max\!\Big(0,\; (\max(S_{g,d}) - \min(S_{g,d}) + 1) - |S_{g,d}|\Big)
   $$

   
   where $S_{g,d}$ is the set of distinct slot indices assigned to group $g$ on day $d$ (evaluated whenever $|S_{g,d}| \ge 2$).

$$
\text{Soft}(X) = 5 \cdot S_1(X) + 1 \cdot S_2(X)
$$

#### C. Lexicographic Ranking & Normalized Scalar Fitness

* **Lexicographic Tuple Fitness:** Each candidate schedule is evaluated as $\big(\text{Hard}(X), \text{Soft}(X)\big)$. Candidate $X_1$ strictly dominates $X_2$ if $\text{Hard}(X_1) < \text{Hard}(X_2)$, or if $\text{Hard}(X_1) = \text{Hard}(X_2)$ and $\text{Soft}(X_1) < \text{Soft}(X_2)$.

* **Scalar Penalty & Normalized Fitness (for Convergence Plots):**
  

  $$
  \text{Penalty}(X) = W_H \cdot \text{Hard}(X) + \text{Soft}(X), \qquad W_H = 100
  $$

  $$
  F(X) = \frac{1}{1 + \text{Penalty}(X)} \in (0, 1]
  $$

* The evaluator also outputs `clashing_indices` (consumed directly by the MA local search) and structured `constraint_logs` (rendered directly in the `Constraint Analysis` tab).

### 4.4 Genetic Algorithm (GA) Pipeline

1. **Initialization:** Generate $N_{\text{pop}}$ random chromosomes using an isolated `random.Random(seed)` instance for exact reproducibility.

2. **Evaluation:** Compute $\big(\text{Hard}(X), \text{Soft}(X)\big)$ and increment the `evaluations_used` counter.

3. **Elitism:** Copy the top $E = 2$ individuals directly into the next generation to guarantee monotonic best-fitness progression.

4. **Selection:** **Tournament Selection** ($k = 3$) using lexicographic `(Hard, Soft)` comparison.

5. **Crossover:** **Uniform Crossover** with probability $p_c = 0.85$ (with `TwoPointCrossover` also available via the Strategy Pattern for experimentation).

6. **Mutation:** With probability $p_m = 0.10$, randomly reassign $(d_k, s_k, r_k)$ for selected genes.

7. **Termination:** Stop upon reaching `max_generations` or achieving an ideal solution $\big(0, 0\big)$.

### 4.5 Memetic Algorithm (MA) — Two-Phase Local Search

The MA extends `BaseOptimizer` using the exact same evolutionary loop as GA, followed by a **Two-Phase Local Search (Individual Learning)** applied to the top elite individuals (top $15\% - 20\%$ of each generation, capped at `local_search_steps` per individual) before forming the next generation:

* **Phase 1: Conflict-Guided Repair (triggered when** $\text{Hard}(X) > 0$**):**

  1. Extract the subset of genes actively involved in hard conflicts (`clashing_indices`).

  2. For up to `local_search_steps`: pick a clashing gene and sample candidate free `(day, slot, room)` tuples (First-Improvement strategy).

  3. Accept the move immediately if it strictly reduces $\text{Hard}(X)$, updating occupancy lookup maps incrementally to avoid full-schedule recomputation.

* **Phase 2: Elite Soft-Constraint Hill-Climbing (triggered when** $\text{Hard}(X) = 0$**):**

  1. Identify genes contributing to elective overlaps ($S_1$) or boundary slots on days with student idle gaps ($S_2$).

  2. Probe alternative `(day, slot, room)` placements, accepting a move **only if** $\text{Hard}(X') = 0$ **is strictly preserved** and $\text{Soft}(X') < \text{Soft}(X)$.

  3. Terminate once `local_search_steps` is exhausted or $\text{Soft}(X) = 0$.

## 5. API Contract & Single-Server Strategy (Contract-First)

Freeze this contract in `shared/openapi_contract.yaml` on Day 1 so **Eslam** and **Bahy** can build in parallel without blocking each other:

| Method | Endpoint | Purpose | 
| ----- | ----- | ----- | 
| `GET` | `/api/v1/scenarios/sample` | Returns the default sample problem (4 courses, 5 lecturers, 3 rooms) for `Load Sample Problem`. | 
| `POST` | `/api/v1/scenarios/generate` | Generates a guaranteed-solvable scenario (`small`, `medium`, `large`, or custom counts). | 
| `POST` | `/api/v1/scenarios/validate` | Validates user inputs (e.g., lecturer total hours $\le D \times S$, non-empty rooms/courses) and returns messages for the bottom validation bar. | 
| `POST` | `/api/v1/optimize/ga` | Starts a standalone **GA** run in the background and returns `job_id`. | 
| `POST` | `/api/v1/optimize/ma` | Starts a standalone **MA** run in the background and returns `job_id`. | 
| `POST` | `/api/v1/optimize/compare` | Runs **GA then MA** on the exact same problem and `seed` for fair comparison, returning `job_id`. | 
| `GET` | `/api/v1/jobs/{job_id}` | Polling endpoint (every `400ms`) returning job state (`processing` / `completed` / `failed`), current generation, progress percentage, and final results (`events`, `hard_breakdown`, `constraint_logs`, `history`, `metrics`). | 
| `GET` | `/api/v1/jobs/{job_id}/export-plots` | Generates and serves high-resolution (300 DPI) `Matplotlib` comparison PNGs ready for the report. | 

### Single-Server Delivery Strategy (Lightweight Alternative to Heavy Docker)

* **During Development (Days 1–4):** Eslam runs `uvicorn app.main:app --reload --port 8000` and Bahy runs `flutter run -d chrome` for instant Hot Reload.

* **During Delivery & Defense (Days 5–7):** Bahy builds the static web bundle (`flutter build web`), and FastAPI automatically serves `frontend/build/web` at `/` via `StaticFiles`.

* **Live Defense Launch:** Double-clicking `run_demo.bat` starts the single server and opens `http://localhost:8000` with zero CORS issues, no dual terminals, and offline reliability. *(An optional 12-line Python-only `Dockerfile` can be included for portfolio polish without complicating the defense.)*

## 6. Team Workflow & AI-Agent Playbook (7-Day Parallel Sprint)

### 6.1 Role Distribution (Eslam & Bahy)

To satisfy the course requirement of balanced contribution across all phases and explicit role attribution in the report:

* **Eslam (Lead: Backend, AI Core Engine, API & Scientific Benchmarking):**

  * Designs and implements `domain/` (`entities`, `problem`, `chromosome`, `fitness`) and `core/` (`BaseOptimizer`, Operators, `GA`, `TwoPhaseLocalSearch`, `MA`).

  * Builds `services/` (`scenario_generator`, `validator`, `runner_service`, `job_manager`, `plot_exporter`) and the FastAPI `api/` layer.

  * Writes the `pytest` suite, runs multi-seed benchmarks via `experiments/run_benchmarks.py`, and exports 300 DPI Matplotlib figures.

  * Authors the technical report sections: `Applied Algorithms`, `Experiments & Results`, and `Analysis, Discussion & Future Work`.

* **Bahy (Lead: Flutter Web GUI from Stitch, System Diagrams & Report Assembly):**

  * Converts the refined Stitch design (Section 2.1) into a clean, modular **Flutter Web** application (`Problem Setup`, `Optimize`, and 3-tab `Results` with `fl_chart`).

  * Implements `api_client.dart`, wires screens to mock payloads first and live FastAPI endpoints second, and produces the `flutter build web` bundle.

  * Creates all required report diagrams (`Use-Case Diagram`, `Architecture/Class Diagram`, `GA Flowchart`, `MA Flowchart`).

  * Conducts the **Literature Review (5 Academic Papers)** from Google Scholar, documents **Similar Applications** (*aSc TimeTables*, *FET*, *UniTime*), and handles final report formatting and Hard Copy printing.

* **Shared Responsibilities:**

  * Freezing `shared/openapi_contract.yaml` and `AGENTS.md` on Day 1.

  * End-to-end integration and edge-case testing on Days 4–5.

  * Defense rehearsal and full-codebase mastery on Day 7.

### 6.2 Mandatory Rules in `AGENTS.md` for Guiding AI Coding Agents

Place `AGENTS.md` (or `.cursorrules`) in the repository root before prompting any coding agent:

1. **Contract is Law:** Any schema or endpoint change must be updated in `shared/openapi_contract.yaml` first.

2. **Zero Hardcoded Data:** Never embed fixed courses, lecturers, or rooms inside `core/` or `domain/`.

3. **Strict Layer Isolation:** `domain/` and `core/` must never import `fastapi` or API route modules.

4. **Deterministic Seeds:** Every optimizer must accept `seed: int` and use a local `random.Random(seed)` instance (never mutating Python's global `random` state).

5. **Test-First for AI Core:** Always prompt the agent to write `pytest` tests for `fitness.py` and `local_search.py` before accepting algorithm implementations.

6. **Git Hygiene:** Use dedicated branches (`feat/backend-ai` for Eslam, `feat/flutter-ui` for Bahy) and merge daily into `dev` only after tests pass.

### 6.3 Day-by-Day Execution Schedule (7 Days)

#### Day 1: Contract Freeze, Domain Core & Flutter Shell

* **Together (First 2 Hours — Critical Sync):**

  * Initialize the GitHub monorepo, create `AGENTS.md`, freeze `shared/openapi_contract.yaml`, and generate `shared/mock_payloads/*.json` (including `sample_small.json` and `mock_compare_result.json`).

* **Eslam:**

  * Implement `backend/app/domain/` (`entities.py`, `problem.py`, `chromosome.py`, `fitness.py`).

  * Ensure `fitness.py` accurately evaluates the 3 Hard + 2 Soft constraints and returns `clashing_indices` and `constraint_logs`.

  * Write `tests/test_fitness.py` and verify 100% pass rate on clashes, elective overlaps, and daily idle gaps.

* **Bahy:**

  * Scaffold the **Flutter Web** project with Stitch's exact design tokens (`theme.dart`: `#1E3A5F`, `#0F766E`, `#F8FAFC`, `Inter`, `JetBrains Mono`).

  * Build the persistent navigation shell (`Sidebar` + `Top Bar` + switching between the 3 main screens).

  * Generate Dart models matching `openapi_contract.yaml` and verify parsing of `sample_small.json`.

* **Day 1 Checkpoint:** All fitness unit tests pass 100% + Flutter Web shell renders and parses mock JSON cleanly.

#### Day 2: GA Core Engine + FastAPI Skeleton & Problem Setup / Optimize UI

* **Eslam:**

  * Build `core/base_optimizer.py`, Strategy operators (`selection.py`, `crossover.py`, `mutation.py`), and `genetic_algorithm.py`.

  * Write `tests/test_ga.py` and validate GA convergence on `sample_small.json` and `sample_medium.json` via console.

  * Implement `services/scenario_generator.py`, `validator.py`, and the FastAPI skeleton (`main.py`, `schemas.py`, `routes/scenarios.py`).

* **Bahy:**

  * Implement **Screen 1 (`Problem Setup`)** with 4 streamlined tabs:

    1. `Courses, Lecturers & Rooms` (inline add/delete).

    2. `Student Groups & Electives` (mandatory courses + non-overlapping elective pairs).

    3. `Course Requirements Matrix` (live-editable integer table with auto-updating Row, Column, and Grand totals).

    4. `Working Days & Slots` (working day checkboxes, start time, 1-hour slots per day, and live summary strip).

    * Include top action buttons: `Import JSON`, `Export JSON`, `Load Sample`, `Generate Scenario`, `Clear`.

  * Implement **Screen 2 (`Optimize`)**: 3 mode cards (`GA`, `MA`, `Compare Both`), parameter inputs (`pop_size`, `max_generations`, `crossover_prob`, `mutation_prob`, `seed`, and conditional `local_search_steps`), and `Ready / Processing / Failed` states.

* **Day 2 Checkpoint:** GA visibly reduces conflicts on console + Problem Setup and Optimize screens are fully interactive in Flutter.

#### Day 3: Memetic Algorithm (Two-Phase LS), Job Manager & Results UI

* **Eslam:**

  * Implement `core/local_search.py` (Phase 1 Conflict Repair + Phase 2 Soft Hill-Climbing) and `memetic_algorithm.py`.

  * Write `tests/test_ma.py` and run console comparisons on `sample_medium.json`, profiling and optimizing local search occupancy lookups for speed.

  * Implement `services/runner_service.py`, `job_manager.py`, complete `routes/optimize.py` (`ga`, `ma`, `compare`, `jobs/{id}`), and add `tests/test_api.py`.

* **Bahy:**

  * Implement **Screen 3 (`Results`)** with 3 internal tabs wired to `mock_compare_result.json`:

    1. **Tab 1 (`Timetable`):** Clean 1-slot-per-row weekly grid with course color coding, 4 filters (`Student Group`, `Lecturer`, `Classroom`, `Algorithm Result`), and red highlighting for any remaining clashes.

    2. **Tab 2 (`Constraint Analysis`):** Feasibility banner, 3 Hard Constraints card, 2 Soft Constraints card with formula, and `Constraint Details Log` table.

    3. **Tab 3 (`Algorithm Comparison`):** Metrics comparison table, `fl_chart` convergence line charts (GA vs MA over Generations), and Execution Time / Final Quality horizontal bar charts.

* **Day 3 Checkpoint:** Full FastAPI backend passes tests on Swagger with MA outperforming GA + Results UI fully renders mock payloads.

#### Day 4: Full End-to-End Integration & Matplotlib Plot Exporter

* **Eslam:**

  * Build `services/plot_exporter.py` to generate publication-quality Matplotlib figures (300 DPI PNG) via `/export-plots` and for the report.

  * Optimize execution speed so `sample_large.json` completes in under 10–15 seconds during live defense demos.

  * Pair with Bahy to iron out any serialization mismatches across endpoints.

* **Bahy:**

  * Replace mock data with live `api_client.dart` calls and wire `GET /api/v1/jobs/{id}` polling with a live generation progress bar during `State: Processing`.

  * Verify the full user flow end-to-end: `Generate/Import` $\rightarrow$ `Edit Matrix` $\rightarrow$ `Validate` $\rightarrow$ `Run GA / MA / Compare` $\rightarrow$ `Inspect Timetable, Constraints & Charts`.

* **Day 4 Checkpoint:** Complete application working end-to-end without errors.

#### Day 5: Scientific Benchmarks, Single-Server Build & System Diagrams

* **Eslam:**

  * Execute `backend/experiments/run_benchmarks.py` across **3 benchmark scales** (5–10 random seeds per scale to report $\mu \pm \sigma$):

    1. **Small Faculty:** 5 lecturers, 4–8 courses, 3 groups, 3–4 rooms, $5 \text{ days} \times 6 \text{ slots}$.

    2. **Medium Faculty:** 10 lecturers, 16 courses, 4 groups, 6 rooms, $5 \text{ days} \times 6 \text{ slots}$.

    3. **Large Faculty (Stress Test):** 18 lecturers, 30 courses, 6 groups, 10 rooms, $5 \text{ days} \times 7 \text{ slots}$.

  * Run a **Hyperparameter Sensitivity Experiment** (varying `pop_size`, `mutation_prob`, and `local_search_steps`) to scientifically justify parameter choices in the report.

  * Export all tables and 300 DPI plots to `docs/plots/`.

* **Bahy:**

  * Test UI edge cases (empty matrix, infeasible hours exceeding total slots, malformed JSON upload).

  * Run `flutter build web`, verify `StaticFiles` hosting inside `main.py`, and test `run_demo.bat` on `http://localhost:8000` (plus optional lightweight `Dockerfile`).

  * Finalize all report diagrams in `docs/diagrams/`: `Use-Case Diagram`, `Architecture/Class Diagram`, `GA Flowchart`, and `MA Flowchart`.

* **Day 5 Checkpoint:** Code Freeze + 1-click offline demo verified + all benchmark plots and UML/flow diagrams finalized.

#### Day 6: Comprehensive Academic Report Writing

* **Bahy:**

  * Cover Page (student names, IDs, academic level, department/section, **explicit role breakdown**, placeholder for Shortened URL).

  * **Section 1 (Introduction & Overview):** Problem definition, **Similar Applications** (*aSc TimeTables*, *FET Free Timetabling*, *UniTime*), and a **Literature Review of 5 Academic Papers** from Google Scholar covering GA and MA approaches to university timetabling.

  * **Section 2 (Proposed Solution):** Core user functionalities + **Use-Case Diagram** + Development Platform stack (Python, FastAPI, NumPy, Matplotlib, Flutter Web).

* **Eslam:**

  * **Section 3 (Applied Algorithms):** Direct 1-hour session encoding, LaTeX equations for Hard/Soft constraints and Lexicographic Fitness, GA and Two-Phase MA mechanics, plus Block Diagrams and Flowcharts.

  * **Section 4 (Experiments & Results):** Hyperparameter rationale, Small/Medium/Large benchmark tables ($\mu \pm \sigma$), 300 DPI convergence plots, and screenshots of generated timetables and Constraint Analysis.

  * **Section 5 (Analysis, Discussion & Future Work):** Analysis of why MA converges faster and yields lower soft penalties despite higher per-generation cost, strengths/limitations, and future extensions (e.g., lecturer availability preferences, room capacities/lab types).

* **Day 6 Checkpoint:** Complete report proofread, formatted, and ready for printing.

#### Day 7: Packaging, Printing, Drive Link & Defense Rehearsal

* **Morning:**

  * Upload clean source code, sample JSON files, benchmark plots, and the PDF report to a public Google Drive folder; generate a **Shortened URL**, insert it into the report cover page, and verify accessibility in an Incognito browser window.

  * Print the **Hard Copy** of the report.

* **Evening (Defense & Code-Mastery Rehearsal — 45 Minutes):**

  * Conduct a live mock Q&A between **Eslam** and **Bahy** to ensure confident defense of every design decision and line of code:

    1. *How is the chromosome encoded in code, and why did you choose Direct 1-Hour Session Encoding?*

    2. *What is the exact architectural difference between `genetic_algorithm.py` and `memetic_algorithm.py`?*

    3. *Why did MA achieve* $0$ *hard violations and lower soft penalties even though a single MA generation takes longer than a GA generation?*

    4. *Open `fitness.py` and point directly to the 3 hard constraints and the soft constraint formula (*$5 \cdot S_1 + 1 \cdot S_2$*).*

    5. *Live demo drill: Modify the Course Requirements Matrix, run GA alone, run MA alone, then inspect the comparison plots and Constraint Analysis.*

## 7. Ready-to-Use AI Agent Starter Prompts

### Prompt for Eslam's Agent (Backend & AI Core)

> "Follow `AGENTS.md` and `shared/openapi_contract.yaml` strictly. Build a Clean Modular Python 3.11 FastAPI backend in `backend/` with 4 isolated layers:
>
> 1. `app/domain/`: Pure Python entities (`Course`, `Lecturer`, `Classroom`, `StudentGroup`, `ElectivePair`, `SessionUnit`), `TimetableProblem` (including the integer Course Requirements Matrix and `days`/`slots_per_day`), `TimetableChromosome` (direct 1-hour session encoding `(day, slot, room)`), and `fitness.py` computing lexicographic `(hard_violations, soft_penalty)` where `hard = lecturer_clashes + room_clashes + mandatory_group_clashes` and `soft = 5 * elective_pair_overlaps + 1 * student_daily_idle_gaps`, returning `clashing_indices`, `hard_breakdown`, and structured `constraint_logs`. Write `tests/test_fitness.py` first.
>
> 2. `app/core/`: Abstract `BaseOptimizer`, Strategy operators (`TournamentSelection k=3`, `UniformCrossover`, `RandomSlotRoomMutation`), `GeneticAlgorithm`, `TwoPhaseLocalSearch` (Phase 1 conflict-guided repair on `clashing_indices`; Phase 2 soft-penalty hill-climbing preserving `hard == 0`), and `MemeticAlgorithm` applying local search to the top 15% elite individuals per generation. All randomness must use local `random.Random(seed)`.
>
> 3. `app/services/` & `app/api/`: Solvable `scenario_generator.py`, `validator.py`, in-memory `job_manager.py` for polling `/jobs/{id}`, `plot_exporter.py` (Matplotlib 300 DPI), and FastAPI routes plus conditional `StaticFiles` mounting of `../frontend/build/web`."

### Prompt for Bahy's Agent (Flutter Web UI from Stitch)

> "Build a clean, feature-modular Flutter Web application in `frontend/` matching the Stitch design tokens (`Primary #1E3A5F`, `Accent #0F766E`, `Background #F8FAFC`, `Surface #FFFFFF`, `Inter` + `JetBrains Mono`) and `shared/openapi_contract.yaml`. Implement the 3-screen persistent sidebar layout:
>
> 1. `Problem Setup`: Summary strip + 4 clean tabs (`Courses, Lecturers & Rooms`, `Student Groups & Electives`, `Course Requirements Matrix` with live row/col/grand totals, `Working Days & Slots`) + top actions (`Import JSON`, `Export JSON`, `Load Sample`, `Generate Scenario`, `Clear`) + bottom live validation bar. Omit lecturer availability blocked grids, multi-hour session splitting, and separate department CRUD tables.
>
> 2. `Optimize`: 3 mode cards (`GA`, `MA`, `Compare Both`), parameter inputs (`pop_size`, `max_generations`, `crossover_prob`, `mutation_prob`, `seed`, and conditional `local_search_steps`), `Reset to Defaults`, and `Run Optimization` polling `GET /api/v1/jobs/{id}` with `Ready / Processing / Failed` states and a live generation progress bar.
>
> 3. `Results`: 3 tabs — (a) `Timetable` 1-slot-per-row weekly grid with Group/Lecturer/Room/Algorithm filters and red conflict highlighting; (b) `Constraint Analysis` with feasibility banner, 3 Hard + 2 Soft cards, and Constraint Details Log table; (c) `Algorithm Comparison` with metrics table, `fl_chart` convergence curves (GA vs MA over generations), and execution time / quality comparison bars."

## 8. Hyperparameters Rationale Table (Ready for Report & Defense)

| Parameter | Default Value | Scientific Design Rationale | 
| ----- | ----- | ----- | 
| **Population Size (**$N_{\text{pop}}$**)** | $60 - 80$ | Smaller populations risk premature convergence; larger populations increase MA runtime overhead without proportional quality gains. | 
| **Max Generations** | $150 - 250$ | Sufficient to highlight MA's rapid early convergence while giving GA fair room to evolve in convergence plots. | 
| **Selection (Tournament** $k$**)** | $k = 3$ | Balances selection pressure and genetic diversity better than high-$k$ tournaments while natively supporting lexicographic `(Hard, Soft)` comparison. | 
| **Crossover Probability (**$p_c$**)** | $0.85$ | Standard high recombination rate promoting global exploration and exchange of conflict-free schedule blocks. | 
| **Mutation Probability (**$p_m$**)** | $0.10$ | Balanced perturbation rate that escapes local optima without destroying well-formed schedule structures. | 
| **Elitism Count (**$E$**)** | $2$ individuals | Mathematically guarantees that the best `(Hard, Soft)` fitness never degrades across generations. | 
| **MA Local Search Rate (**$p_{ls}$**)** | Top $15\%$ | Restricting local search to elite individuals avoids excessive Lamarckian computational overhead while maximizing solution quality. | 
| **MA Local Search Steps** | $10 - 15$ | Enough moves to resolve immediate clashes and tighten daily gaps per generation without slowing down execution. | 
| **Random Seed** | $42$ (editable) | Guarantees identical initial populations and full experimental reproducibility when comparing GA against MA. | 

## 9. Pre-Submission Quality Checklist (Ensuring Full Marks)

* \[ \] **Clean Python AI Core:** Both GA and MA are written in pure, modular Python inside `domain/` and `core/` using the Strategy Pattern.

* \[ \] **Separate Execution & Fair Comparison:** Users can run **GA independently**, **MA independently**, or **Compare Both** under identical inputs and random seeds.

* \[ \] **Dynamic Inputs (Zero Hardcoding):** Full manual editing of entities and the Course Requirements Matrix + JSON Import/Export + Dynamic Scenario Generator.

* \[ \] **Two-Phase Local Search:** MA repairs the 3 Hard Clashes first, then improves the 2 Soft Penalties without breaking feasibility.

* \[ \] **Stitch-Aligned GUI:** Clean Flutter Web UI matching the backend 1:1 with zero disconnected ("dead") controls.

* \[ \] **Scientific Benchmarks & Plots:** Multi-seed experiments across 3 scales (`Small`, `Medium`, `Large`) reporting $\mu \pm \sigma$ tables and 300 DPI Matplotlib figures.

* \[ \] **Required Diagrams:** Included clearly in the report (`Use-Case`, `Architecture/Class`, `GA Flowchart`, `MA Flowchart`).

* \[ \] **Literature Review:** 5 real academic papers from Google Scholar + overview of 3 similar commercial/open-source applications.

* \[ \] **Hard Copy + Live Link:** Printed report with full team details, explicit role attribution, and a verified Shortened URL to the shared code & report folder.

* \[ \] **1-Click Demo Ready:** `run_demo.bat` launches the single-server app (FastAPI + Flutter Web) offline on `http://localhost:8000` for the defense.