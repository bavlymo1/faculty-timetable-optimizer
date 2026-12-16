# Faculty Timetable Optimizer

AI310/CS361 — Artificial Intelligence, Helwan University, Fall 2026

Build weekly teaching schedules and compare a genetic algorithm (GA) with a memetic algorithm (MA). The Flutter Web interface edits courses, lecturers, groups, rooms and teaching requirements. FastAPI runs the optimizer and SQLite stores job history.

## Run the application

Start Docker Desktop with Linux containers. From the repository root in PowerShell, run the launcher.

```powershell
.\run_demo.bat
```

The first build requires internet access. The launcher waits for [API health](http://localhost:8010/api/health) and opens [the application](http://localhost:8010). On other platforms run `docker compose up --build -d` and open the same address.

If startup fails, check that port 8010 is free and run `docker compose logs --tail 50`. Stop with `docker compose down`. The named Docker volume retains job history.

## Compare two timetables

1. In **Problem Setup**, choose **Load Sample → SWE Faculty (110h)**. The sample has 55 two-hour sessions and course-specific room restrictions.
2. Select **Validate with API**. Review any warnings.
3. Open **Optimize → Compare Both**, keep seed 42 and select **Start Optimization**.
4. In **Results**, switch between GA and MA. Use **Constraint Analysis** to inspect red timetable entries and **Comparison** to compare scores, runtimes and evaluations. Reopen saved runs from **History**.

Both algorithms use tournament selection, uniform crossover, mutation and elitism. MA also attempts local repairs and improvements. All scored trials count toward the same evaluation limit. A completed job can still contain conflicts.

The optimizer first minimizes clashes involving lecturers, rooms and mandatory groups. Zero hard violations means the schedule is feasible under the modeled constraints. For equal hard scores, each elective overlap adds five penalty points and each idle group slot adds one.

## Project resources

- [Sample datasets](frontend/assets/samples) and [OpenAPI contract](shared/openapi_contract.yaml)
- [Editable diagrams](docs/diagrams)
- [Five-dataset benchmark results](backend/experiments/results/summary.md) and [SWE sensitivity study](backend/experiments/results/sensitivity_summary.md)

## Development checks

### Application screenshots

The SWE Faculty sample places 55 sessions across four teaching days.

![Optimized weekly timetable with zero clashes and no idle slots](docs/screenshots/optimized-timetable.png)

<details>
<summary>Configure and run a comparison</summary>

![SWE Faculty courses and teaching resources](docs/screenshots/problem-setup.png)

![GA and MA settings for the paired run](docs/screenshots/algorithm-settings.png)

![Live fitness history while GA runs and MA waits](docs/screenshots/live-progress.png)

![Hard violations, soft penalties and execution times in the live comparison](docs/screenshots/convergence.png)

</details>

<details>
<summary>Inspect timetable conflicts and scores from the original report</summary>

These screenshots come from the report run. Its scores and timings differ from the live comparison above.

![GA timetable with conflicting sessions outlined in red](docs/screenshots/ga-conflicts.png)

![Hard and soft constraint breakdown](docs/screenshots/constraint-analysis.png)

![GA and MA scores in the report run](docs/screenshots/algorithm-comparison.png)

</details>

### Run checks

Use Python 3.13 and Flutter 3.50.1 to match the Docker build. From the repository root in PowerShell run the following commands.

```powershell
Set-Location backend
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
.\.venv\Scripts\python.exe -m pytest -q
Set-Location ../frontend
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```

To regenerate the experimental outputs, run these commands from the backend directory. They overwrite the corresponding CSV files, summaries and plots.

```powershell
.\.venv\Scripts\python.exe experiments/run_benchmarks.py
.\.venv\Scripts\python.exe experiments/run_sensitivity.py
```
