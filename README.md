# sncb-dbt

## What is this?
The **T** (Transform) of an ELT pipeline on Belgian train departures, from the [iRail](https://docs.irail.be/) API.
The Extract and Load parts live in [irail-ingestion](https://github.com/sanneau/irail-ingestion), with the Azure
infrastructure (Terraform) and its CI. This project turns the bronze tables into the silver and gold layers, on
**Azure Databricks** (Unity Catalog `sncb`, SQL warehouse `wh-sncb-dev`).

## Architecture
```
iRail API ──► Container Apps jobs (irail-ingestion)          liveboard every 5 min · stations every day at 04:00
          ──► ADLS Gen2, container bronze/ (JSON files)
          ──► Databricks job sncb-bronze-to-gold-dev          every day at 04:30 (Brussels)
                ① load_bronze        Auto Loader (availableNow)   ──► sncb.bronze.liveboard, sncb.bronze.stations
                ② build_silver_gold  dbt deps + dbt build         ──► sncb.silver (staging, snapshot, vault)
                   (runs only if ① succeeded)                     ──► sncb.gold (star schema + aggregates)
```
- The collection runs often (it is free and keeps every departure); the processing runs once a day (it is billed
  while the compute is on).
- Task ② depends on task ①: the gold layer is never built on an incomplete bronze layer.

## Models and their grain
| Layer | Model | Schema | One row = | Materialization |
|---|---|---|---|---|
| staging | `stg_departures` | silver | one departure, deduplicated (the latest collection wins) | table |
| staging | `stg_stations` | silver | one station, from the latest stations file | table |
| snapshot | `snp_stations` | silver | one **version** of a station (SCD 2: `dbt_valid_from` / `dbt_valid_to`) | snapshot |
| vault | `hub_station` | silver | one station (business key + hash key) | table |
| vault | `sat_station` | silver | one version of a station's attributes (`hash_diff`) | table |
| marts | `fct_departures` | gold | one departure: departure station × vehicle × scheduled time | incremental |
| marts | `dim_stations` | gold | one version of a station (SCD 2), `station_key` = hash(station_id, valid_from) | table |
| marts | `dim_date` | gold | one day (Brussels time), `date_key` = `YYYYMMDD` | table |
| marts | `station_punctuality` | gold | one departure station | table |
| marts | `hour_punctuality` | gold | one local hour | table |
| marts | `train_type_punctuality` | gold | one train type (IC, S, L…) | table |

- The **star schema** is `fct_departures` + `dim_stations` + `dim_date`. The fact joins the station version that
  was valid at the departure time (`valid_from <= scheduled_at < valid_to`).
- The grain of `fct_departures` is tested (`dbt_utils.unique_combination_of_columns`), like every primary key.
- The schema of a model comes from `dbt_project.yml` (`marts` → `gold`); the macro `generate_schema_name` uses that
  name as is, so the marts land in `sncb.gold` and the rest in the default schema `sncb.silver`.

## History and incremental loads
- **`snp_stations`** keeps every change of a station (strategy `check` on a `row_hash`). It is never rebuilt, only
  appended to: it is the only place where the station history lives (Delta time travel can restore it).
- **`fct_departures`** is incremental (`delete+insert` on its grain): a normal build only reprocesses the last
  3 days of collection, so late files are picked up. `--full-refresh` rebuilds it from the whole bronze layer and
  never touches the snapshot.

## Data quality
- `dbt build` runs the tests in DAG order: a failing test (`severity: error`) stops the models that depend on it.
- One test is a **warning** (`severity: warn`): two station ids from iRail do not follow the documented format
  (`BE.NMBS.` + 9 digits). No departure points to them, so blocking the pipeline would be a false alarm.
- The star schema is tested: unique `date_key`, every `date_key` of the fact exists in `dim_date` (`relationships`),
  `tranche_retard` only takes the expected values (`accepted_values`).

## Documentation
Every model and column is described in the `_*.yml` files next to the SQL. To browse it with the lineage graph:
```bash
uv run --env-file ../.env dbt docs generate --target databricks
uv run --env-file ../.env dbt docs serve
```
The decisions (why DuckDB, then why Databricks) are in [docs/decisions.md](docs/decisions.md).

## CI
On every pull request and after every merge on `main` (`.github/workflows/ci.yml`): `uv sync --locked`,
`sqlfmt --check .`, then `dbt deps` and `dbt parse` (every `ref()`, `source()`, YAML file and macro is checked,
without a connection). There is no `dbt build` in the CI: the runner has no access to the Databricks workspace.

## How to run (locally, against Databricks)
1. `uv sync`
2. `cp .env.example .env`, then set `TOKEN_DATABRICKS` (a personal access token of the workspace; `.env` is ignored
   by Git).
3. In `~/.dbt/profiles.yml`, a `databricks` target: host of the workspace, `http_path` of the SQL warehouse,
   catalog `sncb`, schema `silver`, `token: "{{ env_var('TOKEN_DATABRICKS') }}"`.
4. From `sncb_dbt/`:
```bash
uv run --env-file ../.env dbt deps
uv run --env-file ../.env dbt build --target databricks                         # everything, in DAG order
uv run --env-file ../.env dbt build --target databricks --select fct_departures+   # one model and its children
uv run --env-file ../.env dbt show --target databricks --select stg_departures     # 5 rows
```
Each command wakes the SQL warehouse (billed while it is on; it stops after 5 idle minutes).
In production, the Databricks job runs the same `dbt build` every night.

## Before committing
```bash
uv run sqlfmt sncb_dbt/models sncb_dbt/macros sncb_dbt/analyses
```

## Power BI
A first dashboard was built on the DuckDB version of the project (see `docs/`): departures, cancellations,
average delay and on-time rate, by station, hour and weekday.
