-- One JSON file holds many hours: arrays of the same length, one per variable.
-- posexplode gives one row per hour and its position, used to read the other arrays.
-- The same hour can be collected twice: the QUALIFY keeps the latest collection.
{{ config(materialized='table') }}

with
    parsed as (
        select
            station_id,
            cast(fetched_at as timestamp) as fetched_at,
            from_json(
                hourly,
                'time array<string>, temperature_2m array<double>, precipitation array<double>, snowfall array<double>, wind_gusts_10m array<double>'
            ) as h,
            _source_file as source_file
        from {{ source('bronze', 'weather') }}
    ),
    hours as (
        select
            station_id,
            fetched_at,
            h,
            source_file,
            posexplode(h.time) as (pos, hour_utc)
        from parsed
    ),
    typed as (
        select
            station_id,
            cast(concat(hour_utc, ':00Z') as timestamp) as weather_hour,
            h.temperature_2m[pos] as temperature_c,
            h.precipitation[pos] as precipitation_mm,
            h.snowfall[pos] as snowfall_cm,
            h.wind_gusts_10m[pos] as wind_gusts_kmh,
            fetched_at,
            source_file
        from hours
    )
select *
from typed
qualify
    row_number() over (partition by station_id, weather_hour order by fetched_at desc)
    = 1
