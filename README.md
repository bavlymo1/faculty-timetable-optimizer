# Faculty Timetable Optimizer

University timetable scheduling becomes complicated when lecturers, classrooms, teaching hours, and student course combinations compete for the same time slots.

We're building a scheduling tool that tackles this problem using Genetic Algorithms (GA) and Memetic Algorithms (MA), with a web interface for configuring scheduling problems, generating timetables, and comparing algorithm performance.

Developed as part of **AI310/CS361 — Artificial Intelligence, Helwan University, Fall 2026.**

## What We're Building

- Configurable courses, lecturers, classrooms, and student groups.
- Automatic timetable generation based on required teaching hours.
- Conflict detection and elective course overlap reduction.
- Interactive timetable visualization.
- GA and MA performance comparison through execution time, fitness, and convergence.

## Optimization Approach

Both algorithms use a shared evolutionary engine implemented from scratch in Python.

- **GA:** Tournament selection, uniform crossover, mutation, and elitism.
- **MA:** Extends GA with a two-phase local search to resolve conflicts and improve timetable quality.

Our fitness function prioritizes feasible schedules before minimizing elective overlaps and student timetable gaps.

## Tech Stack

| Backend | Frontend |
|---|---|
| Python | Dart |
| FastAPI | Flutter Web |
| Pydantic | Cubit |
| Pytest | Flutter Test |
| Matplotlib | fl_chart |

## Project Structure

```text
faculty-timetable-optimizer/
├── backend/       # API and optimization engine
├── frontend/      # Flutter Web application
└── README.md
```

We follow a lean architecture that keeps the optimization logic independent of the API and user interface.

## Getting Started

### Backend

```powershell
cd backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
python -m uvicorn app.main:app --reload
```

API documentation: http://localhost:8000/docs

### Frontend

From a separate terminal:

```bash
cd frontend
flutter pub get
flutter run -d chrome
```

### Testing

Backend:

```bash
python -m pytest tests/
```

Frontend:

```bash
flutter analyze
flutter test
```

Run each command from its corresponding project directory.

## Development Progress

- [x] Backend and frontend foundation
- [x] Application layout and navigation
- [x] Initial automated tests
- [ ] Scheduling models and constraint evaluation
- [ ] Genetic Algorithm
- [ ] Memetic Algorithm and local search
- [ ] Problem configuration and timetable visualization
- [ ] Algorithm benchmarking
- [ ] Deployment

## Project Goal

Beyond generating timetables, we want to understand whether adding local search to a Genetic Algorithm produces better scheduling results and whether those improvements justify the additional computational cost.

The project is currently under active development.
