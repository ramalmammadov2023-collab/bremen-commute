# Bremen Commute Comparer

> Software Development & Operation, final project
> Author: **YOUR NAME** (YOUR_GITHUB_USERNAME) · Constructor University

Walk, bike or tram? This project answers a question every student in Bremen asks. A C program compares the three options for your regular trip on **cost**, **time** and an **overall score that puts a price on your time**, and tells you whether a monthly pass is worth buying.

The C program is packaged in Docker, run by Kubernetes (Job and CronJob), tested automatically by GitHub Actions, used through a website, and watched with Prometheus and Grafana.

![Overview](docs/diagram.png)

| Website: result | Website: invalid input |
| --- | --- |
| ![Result](docs/website-result.png) | ![Error](docs/website-error.png) |

<!-- Add your own screenshots after you run the levels, for example:
![GitHub Actions](docs/actions.png)
![Grafana](docs/grafana.png)
-->

---

## The idea

Three ideas from class come back here in a new setting:

| From class | In this project |
| --- | --- |
| Refund calculation | single tickets vs. monthly pass: the **break-even** number of trips |
| Blackjack (choosing between options under rules) | choosing the best option with a **score** |
| Exponential exercise (a function of user parameters) | a function of 7 parameters with strict validation and JSON output |

The twist is the **value of your time** (EUR per hour). The cheapest option is often the slowest, so the program turns time into money and ranks the options by:

```
score = cost per month + hours per month x value of your time      (lower is better)
```

Set the monthly pass to `0` to model a **Semesterticket**.

### The model

All numbers are my own assumptions and live as constants at the top of `commute.c`. Prices are inputs, so nothing depends on the current BSAG tariff.

| Constant | Value | Meaning |
| --- | --- | --- |
| `WALK_KMH` | 5 | walking speed |
| `BIKE_KMH` | 15 | city cycling speed |
| `TRAM_KMH` | 22 | tram/bus speed including stops, without waiting |
| `BIKE_OVERHEAD` | 3 min | unlock, lock, find parking |
| `TRAM_ACCESS` | 8 min | walk to the stop and from the stop |
| `WALK_MAX_KM` | 6 | beyond this walking is marked "not realistic" and cannot win |

For one trip of `d` km and `n` trips per month:

```
walk:  time = d / 5 * 60                 cost = 0
bike:  time = d / 15 * 60 + 3            cost = d * n * bike_cost_per_km
tram:  time = d / 22 * 60 + wait + 8     cost = min(n * single_ticket, monthly_pass)
hours per month  = time * n / 60
break-even trips = ceil(monthly_pass / single_ticket)
```

### Inputs (command-line arguments, in this order)

| # | Name | Allowed values | Example |
| --- | --- | --- | --- |
| 1 | `distance_km` (one way) | > 0 and <= 100 | `6` |
| 2 | `trips_per_month` | > 0 and <= 500 | `40` |
| 3 | `single_ticket_eur` | >= 0 | `3.20` |
| 4 | `monthly_pass_eur` | >= 0 (0 = Semesterticket) | `49` |
| 5 | `bike_cost_per_km` | >= 0 | `0.05` |
| 6 | `tram_wait_min` | 0 to 120 | `6` |
| 7 | `value_of_time_eur_per_hour` | >= 0 | `8` |

The example prices are placeholders. Check the current tariff before trusting a result.

### Output

One JSON object. For `6 40 3.20 49 0.05 6 8`:

```json
{
  "modes": [
    {"name": "walk", "minutes_per_trip": 72.0, "cost_per_month": 0.00, "hours_per_month": 48.0, "score": 384.00, "feasible": true},
    {"name": "bike", "minutes_per_trip": 27.0, "cost_per_month": 12.00, "hours_per_month": 18.0, "score": 156.00, "feasible": true},
    {"name": "tram", "minutes_per_trip": 30.4, "cost_per_month": 49.00, "hours_per_month": 20.2, "score": 210.94, "feasible": true}
  ],
  "cheapest": "walk",
  "fastest": "bike",
  "best_overall": "bike",
  "pass_breakeven_trips": 16,
  "pass_worth_it": true
}
```

On invalid input the program prints `{"error": "..."}` and exits with code `1`.

---

## Files in this repository

| File | Purpose | Level |
| --- | --- | --- |
| `commute.c` | the calculation | 1 |
| `Dockerfile` | multi-stage build: compile on Alpine, run from an empty `scratch` image | 1 |
| `test.sh` | 28 tests of the C program | 1 |
| `Job.yaml` | Kubernetes Job: one calculation | 2 |
| `Job-bad.yaml` | a Job that fails on purpose (text as distance) | 2 |
| `CronJob.yaml` | Kubernetes CronJob: every weekday at 07:00 | 2 |
| `.github/workflows/ci.yml` | pipeline: lint, build-and-test, kubernetes-test, publish | 3 |
| `server.py`, `index.html` | the website (Python standard library only) | 4 |
| `test-web.sh` | 16 tests of the website | 4 |
| `.github/workflows/ci-website.yml` | pipeline for the website | 4 |
| `prometheus.yml`, `alerts.yml`, `docker-compose.yml`, `grafana/` | monitoring | 5 |
| `test-monitoring.sh`, `.github/workflows/ci-monitoring.yml` | monitoring tests and pipeline | 5 |
| `docs/` | images used in this README | |

## Level 0 - Git

1. Create a repository: in the project folder run `git init`, then `git branch -M main`.
2. Check the `.gitignore` (it keeps the compiled `commute` binary and test output out of Git).
3. Make your first commit: `git add .` then `git commit -m "Initial commit"`.
4. Create an empty repository on GitHub (no README), then connect it: `git remote add origin <your-repo-url>`. Check with `git remote -v`.
5. Push it: `git push -u origin main`. Refresh GitHub and confirm your files are there.
6. From now on, commit after each level: `git add .`, `git commit -m "Finish level N"`, `git push`.

## Level 1 - C and Docker

You need `commute.c`, the `Dockerfile` and `test.sh`.

1. Try the program without Docker first (needs `gcc`): `gcc -Wall -Wextra -O2 -o commute commute.c -lm`, then `./commute 6 40 3.20 49 0.05 6 8`.
2. Build the image: `docker build -t commute:1.0 .`
3. Run it: `docker run --rm commute:1.0 6 40 3.20 49 0.05 6 8`. You should see the JSON above.
4. Run `docker run --rm commute:1.0 abc 40 3.20 49 0.05 6 8`. What do you see, and what exit code does it give? (`echo $?` on Mac/Linux.)
5. Check the image size: `docker images commute:1.0`. Why is it so small? (Hint: the `Dockerfile` has two stages and the last one is `scratch`.)
6. Build with a version: `docker build --build-arg VERSION=1.1 -t commute:1.1 .`, then run `docker inspect commute:1.1` and find the `version` label.
7. Run `bash test.sh` and make sure all 28 tests pass. On Windows use Git Bash or WSL.
8. No Docker at hand? Test the local binary instead: `COMMUTE_BIN=./commute bash test.sh`.

## Level 2 - Kubernetes

You need `commute.c`, the `Dockerfile`, `Job.yaml`, `Job-bad.yaml` and `CronJob.yaml`.

1. Build the image first (Level 1): `docker build -t commute:1.0 .`
2. Start a local Kubernetes cluster. Pick **one** option:
   - **minikube**: `minikube start --driver=docker`, then `minikube image load commute:1.0`
   - **Docker Desktop**: Settings, then Kubernetes, tick **Enable Kubernetes**, wait until it runs, then `kubectl config use-context docker-desktop`. No image loading needed.
   - **kind**: `kind create cluster`, then `kind load docker-image commute:1.0`
3. Check the cluster: `kubectl get nodes`. The node must say `Ready`.
4. Run the good Job: `kubectl apply -f Job.yaml`, then `kubectl logs job/commute-job`. You should see the JSON result.
   - If you see `ContainerCreating`, wait a few seconds and run the logs command again.
   - On Windows, if you get an "invalid" error, run `kubectl delete -f Job.yaml` first and repeat this step.
5. Run the bad Job: `kubectl apply -f Job-bad.yaml`. Use `kubectl get jobs`. Which one shows `Failed`? (`commute-bad-job`.)
6. Read why it failed: `kubectl logs job/commute-bad-job`.
7. Change the arguments in `Job.yaml` (for example a 12 km trip: `["12", "40", "3.20", "49", "0.05", "6", "8"]`), delete the old Job with `kubectl delete -f Job.yaml`, apply it again and read the new result. A Job cannot be edited after it is created, so it must be deleted first.
8. Run the CronJob: `kubectl apply -f CronJob.yaml`, then `kubectl get cronjob`. It starts a Job every weekday at 07:00, so do not wait for it. Trigger one by hand: `kubectl create job commute-manual --from=cronjob/commute-cron`
9. Wait a few seconds, then read the result: `kubectl logs job/commute-manual`. List all Jobs with `kubectl get jobs -A`.
10. Clean up: `kubectl delete -f Job.yaml -f Job-bad.yaml -f CronJob.yaml`, then `kubectl delete job commute-manual`. Check with `kubectl get jobs`.

## Level 3 - GitHub Actions

You need `commute.c`, the `Dockerfile`, `Job.yaml`, `Job-bad.yaml`, `CronJob.yaml`, `test.sh` and `.github/workflows/ci.yml`.

1. The workflow file already sits in `.github/workflows/`. Commit and push it to `main` (the repository from Level 0).
2. Open the **Actions** tab. Find the 4 jobs:

   | Job | What it does |
   | --- | --- |
   | `lint` | compiles the C code with warnings as errors, checks the Python syntax and the YAML files |
   | `build-and-test` | builds the image, runs `test.sh`, uploads `test-results.txt` as the `build-output` artifact |
   | `kubernetes-test` | creates a kind cluster, loads the image, checks that the good Job succeeds, the bad Job fails and the CronJob can be triggered |
   | `publish` | only on `main`: pushes the image to GitHub Packages (`ghcr.io`) |

3. Download the `build-output` artifact and open `test-results.txt`.
4. Add a new test to `test.sh` (for example `check "1 km, free time: walking wins" '"best_overall": "walk"' 1 40 3.2 49 0.05 6 0`), commit and push.
5. Break it on purpose: `git checkout -b broken`, change `BIKE_KMH` in `commute.c` from `15.0` to `5.0`, commit, push the branch (`git push -u origin broken`) and watch which job fails. (`build-and-test`: the test "6 km: bike is best overall" no longer passes.)
6. Fix it, merge back into `main` (`git checkout main`, `git merge broken` after fixing, or open a pull request) and check the package in the GitHub **Packages** section.

## Level 4 - Website

You need everything from Level 3 plus `server.py`, `index.html`, `test-web.sh` and `.github/workflows/ci-website.yml`.

1. Make sure the image exists: `docker build -t commute:1.0 .`
2. Start the server: `python3 server.py` (Windows PowerShell: `python server.py`), and open <http://localhost:8000>.
3. Press **Compare** with the default values. Does the result match `docker run --rm commute:1.0 6 40 3.20 49 0.05 6 8`? It should.
4. Type `-3` as distance. Which message do you see, and where does it come from? (Hint: `commute.c`.)
5. Run the website tests: keep `python3 server.py` running in one terminal and run `sh test-web.sh` in another. All 16 tests should pass.
6. No Docker at hand? Start the server on the local binary: `COMMUTE_BIN=./commute python3 server.py`.
7. Commit and push `ci-website.yml`. In the **Actions** tab find the second pipeline, `CI Website`. Does it pass?
8. Add a check to `test-web.sh` (for example `check "20 km: tram is fastest" "/calculate?distance=20&trips=40&single=3.2&pass=49&bikecost=0.05&wait=6&vot=8" '"fastest": "tram"'`), commit and push. Does `CI Website` still pass?

## Level 5 - Monitoring (extra)

Monitoring means watching a running program with numbers: is it up, how many requests, how many errors, how fast. Three tools work together:

| Tool | What it does | Address |
| --- | --- | --- |
| `server.py` | counts what it does and shows the numbers on a `/metrics` page | <http://localhost:8000/metrics> |
| **Prometheus** | visits `/metrics` every 5 seconds and stores the numbers | <http://localhost:9090> |
| **Grafana** | draws the stored numbers as graphs | <http://localhost:3000> |

The numbers are: `commute_calculations_total{result="ok"|"error"}`, `commute_calculation_seconds_sum` and `_count`, and `commute_best_overall_total{mode="walk"|"bike"|"tram"}`, which counts how often each mode wins.

1. Build the image: `docker build -t commute:1.0 .`
2. Start the website so Docker can reach it, with `HOST=0.0.0.0`. Mac / Linux: `HOST=0.0.0.0 python3 server.py`. Windows (PowerShell): `$env:HOST="0.0.0.0"; python server.py`.
3. Open <http://localhost:8000/metrics>. Calculate the default trip on the website, then reload `/metrics`. Which number went up? (`commute_calculations_total` with `result="ok"` and the `bike` winner count.) Now calculate with distance `-3`. Which number goes up this time?
4. In another terminal start Prometheus and Grafana: `docker compose up -d`. The first start downloads images, so it takes a minute. Check with `docker compose ps`.
5. Open Prometheus at <http://localhost:9090>. Go to **Status**, then **Targets**. Is `commute-website` `UP`? Stop `server.py` with Ctrl+C, wait 10 seconds and reload. What does it show now? Start `server.py` again.
6. In Prometheus open **Graph** and run these queries one at a time:
   - `up`: 1 means the website answers, 0 means it does not.
   - `commute_calculations_total`: the counters from step 3.
   - `rate(commute_calculations_total[1m])`: calculations per second over the last minute.
   - `commute_calculation_seconds_sum / commute_calculation_seconds_count`: the average time of one calculation.
   - `commute_best_overall_total`: which mode wins most often.
7. Open Grafana at <http://localhost:3000>, then **Dashboards**, then **Commute Comparer**. Calculate some trips on the website, some good and some bad, and watch the graphs change after a few seconds.
8. Open <http://localhost:9090/alerts> and find `CommuteWebsiteDown`. Stop `server.py` and wait about 30 seconds. What colour is the alert now? Start the server again. Then trigger the other alert, `CommuteManyErrors`, with many bad requests: `for i in $(seq 1 100); do curl -s "localhost:8000/calculate?distance=abc&trips=40&single=3.2&pass=49&bikecost=0.05&wait=6&vot=8" > /dev/null; done`. Does it fire?
9. Run the monitoring tests: keep `server.py` running and run `sh test-monitoring.sh`. All tests should pass.
10. Commit and push `ci-monitoring.yml`. In the **Actions** tab find the third pipeline, `CI Monitoring`. Does it pass?
11. Add a new alert to `alerts.yml` (for example `CommuteSlow` when `commute_calculation_seconds_sum / commute_calculation_seconds_count > 1`). Run `docker compose restart prometheus` and look for it at <http://localhost:9090/alerts>. Add a matching check to `test-monitoring.sh`, commit and push.
12. Break it on purpose: in `prometheus.yml` change `scrape_interval: 5s` to `scrape_interval: 5` (no `s`), commit and push the `broken` branch. Which job fails? (`lint`: `promtool` finds the mistake before anything starts.)
13. Clean up: stop the server with Ctrl+C, then `docker compose down`.

---

## Tests

| Script | Tests | What it covers |
| --- | --- | --- |
| `test.sh` | 28 | normal results, break-even and "pass worth it", how the value of time changes the winner, boundaries (6.0 vs 6.1 km, 100 vs 100.1 km, free tickets), 13 kinds of invalid input (no arguments, text, `nan`, negatives, out of range) |
| `test-web.sh` | 16 | the page, health and metrics endpoints, a valid request, missing and invalid parameters (HTTP 400 with a message), unknown pages (404), a command-injection attempt |
| `test-monitoring.sh` | 8 | the metrics, Prometheus being ready, both alert rules loaded, and Prometheus scraping the website |

I checked the tests themselves by breaking the C code on purpose (changing the bike speed): `test.sh` then reports a failure.

## Design decisions

- **JSON output**: easy to read for the website and easy to check in tests.
- **Strict validation in C, not only on the web page**: the program is safe on its own and the website just passes the error on.
- **`scratch` image**: the binary is linked statically, so the final image contains only the program.
- **`server.py` passes a list of arguments, not a shell string**, so user input can never run as a command.
- **`backoffLimit: 0`** in the Jobs: a wrong input will never succeed on retry.
- **`concurrencyPolicy: Forbid`** in the CronJob: no overlapping runs.
- **`commute_best_overall_total`**: a metric specific to this project, to see which mode people end up with.

## Limitations

- Speeds and overheads are averages; real trips differ (traffic, weather, hills).
- Prices are inputs and are not checked against the official tariff.
- Three modes only: no car, no bike-sharing, no mixed trips.

---

## Setup: install the tools

You need Docker and kubectl, plus one local cluster (minikube, Docker Desktop Kubernetes or kind). Install them once.

| Tool | What it does | Used in |
| --- | --- | --- |
| **Docker** | builds and runs the `commute` image | Level 1 |
| **kubectl** | the command-line tool that talks to Kubernetes | Level 2 |
| **minikube** or **kind** | a small Kubernetes cluster on your own computer | Level 2 |

- **Docker Desktop**: Mac `brew install --cask docker`; Windows `winget install Docker.DockerDesktop` (it uses WSL 2: accept it and restart); Linux: <https://docs.docker.com/engine/install/>. Open it, wait until it is running, then check `docker run --rm hello-world`.
- **kubectl**: Mac `brew install kubectl`; Windows `winget install Kubernetes.kubectl`; Linux: <https://kubernetes.io/docs/tasks/tools/>. Docker Desktop may already include it. Check with `kubectl version --client`.
- **minikube**: Mac `brew install minikube`; Windows `winget install Kubernetes.minikube`; Linux: <https://minikube.sigs.k8s.io/docs/start/>. Open a new terminal, then `minikube start --driver=docker` and `kubectl get nodes`.
- **kind**: Mac `brew install kind`; Windows `winget install Kubernetes.kind`; Linux: <https://kind.sigs.k8s.io/docs/user/quick-start/>. Needs Docker running. Then `kind create cluster`. Remove it later with `kind delete cluster`.
- **Python 3** and **curl** for Levels 4 and 5. On Windows run the `.sh` scripts in Git Bash or WSL.

### Why do we load the image?

`docker build` saves the image in your local Docker. minikube and kind keep their own image storage and cannot see it, so the load command copies the image in. Otherwise Kubernetes tries to download `commute:1.0` from the internet and fails with `ErrImagePull`. The Jobs use `imagePullPolicy: IfNotPresent` so they use the loaded copy. Docker Desktop's built-in Kubernetes shares your local images and needs no loading.

### Common problems

- **"Cannot connect to the Docker daemon"**: Docker Desktop is not running. Start it and wait until it is ready.
- **`command not found`**: close the terminal and open a new one. On Windows a restart can help.
- **`minikube start` fails**: start Docker Desktop first, then `minikube delete` and `minikube start --driver=docker`.
- **`ErrImagePull` or `ImagePullBackOff`**: the image is not in the cluster. Run the load command for your option again.
- **`kubectl` talks to the wrong cluster**: check `kubectl config current-context`. It should say `minikube`, `docker-desktop` or `kind-kind`. Change it with `kubectl config use-context <name>`.
- **The website says "cannot start the calculator"**: Docker is not running, or the image `commute:1.0` is not built. Use `COMMUTE_BIN=./commute` to skip Docker.
- **Prometheus shows the target as DOWN**: start the server with `HOST=0.0.0.0` so Docker can reach it.

## Use of AI

I used an AI assistant (Claude) to help plan the project and to draft code. I chose the idea, set the model constants, read and understood every file, and ran and tested it myself. *(Edit this paragraph so it is true for you, and be ready to explain any file in this repository.)*
