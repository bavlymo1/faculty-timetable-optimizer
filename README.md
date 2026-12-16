# Faculty Timetable Optimizer

AI310/CS361 — Artificial Intelligence, Helwan University, Fall 2026

Build weekly teaching schedules and compare a genetic algorithm (GA) with a memetic algorithm (MA). The Flutter Web interface edits courses, lecturers, groups, rooms and teaching requirements. FastAPI runs the optimizer and SQLite stores job history.

## Application screenshots

SWE Faculty sample with 55 sessions across four teaching days. Select any screenshot to view it at full size.

<table>
  <tr>
    <td width="50%" valign="top"><strong>GA scheduling conflicts</strong><br><a href="docs/screenshots/ga-conflicts.png"><img src="docs/screenshots/ga-conflicts.png" width="100%" alt="GA timetable with conflicting sessions outlined in red"></a></td>
    <td width="50%" valign="top"><strong>MA optimized timetable</strong><br><a href="docs/screenshots/optimized-timetable.png"><img src="docs/screenshots/optimized-timetable.png" width="100%" alt="Optimized weekly timetable with zero clashes and no idle slots"></a></td>
  </tr>
  <tr>
    <td width="50%" valign="top"><strong>Problem setup</strong><br><a href="docs/screenshots/problem-setup.png"><img src="docs/screenshots/problem-setup.png" width="100%" alt="SWE Faculty courses and teaching resources"></a></td>
    <td width="50%" valign="top"><strong>Constraint analysis</strong><br><a href="docs/screenshots/constraint-analysis.png"><img src="docs/screenshots/constraint-analysis.png" width="100%" alt="Hard and soft constraint breakdown"></a></td>
  </tr>
  <tr>
    <td width="50%" valign="top"><strong>Algorithm settings</strong><br><a href="docs/screenshots/algorithm-settings.png"><img src="docs/screenshots/algorithm-settings.png" width="100%" alt="GA and MA settings for the paired run"></a></td>
    <td width="50%" valign="top"><strong>Live progress</strong><br><a href="docs/screenshots/live-progress.png"><img src="docs/screenshots/live-progress.png" width="100%" alt="Live fitness history while GA runs and MA waits"></a></td>
  </tr>
  <tr>
    <td width="50%" valign="top"><strong>Results from the report</strong><br><a href="docs/screenshots/algorithm-comparison.png"><img src="docs/screenshots/algorithm-comparison.png" width="100%" alt="GA and MA scores in the report run"></a></td>
    <td width="50%" valign="top"><strong>Convergence in the live run</strong><br><a href="docs/screenshots/convergence.png"><img src="docs/screenshots/convergence.png" width="100%" alt="Hard violations, soft penalties and execution times in the live comparison"></a></td>
  </tr>
</table>

The last row shows separate runs, so scores and timings differ.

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

- Project report ([PDF](docs/report/Faculty-Timetable-Optimizer.pdf), [editable Word document](docs/report/Faculty-Timetable-Optimizer.docx))
- [Sample datasets](frontend/assets/samples) and [OpenAPI contract](shared/openapi_contract.yaml)
- [Editable diagrams](docs/diagrams)
- [Five-dataset benchmark results](backend/experiments/results/summary.md) and [SWE sensitivity study](backend/experiments/results/sensitivity_summary.md)

## Development checks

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
