-- Station names are not kept: they come from stg_stations (single source of truth, no
-- duplicated data)
-- occupancy is not kept: not useful for the analyses
-- The first 3 columns are the grain (one row = one departure)
-- before the QUALIFY below, which lets duplicates through (found on 2026-11-03).
{{ config(materialized='table') }}

with
    exploded as (
        select
            stationinfo:id as departure_station_id,
            `timestamp` as snapshot_epoch,
            _source_file,
            `date`,
            explode(from_json(departures:departure, 'array<string>')) as dep
        from {{ source('bronze', 'liveboard') }}
    ),
    typed as (
        select
            departure_station_id,
            dep:vehicle as vehicle_id,
            timestamp_seconds(cast(dep:time as bigint)) as scheduled_at,
            dep:stationinfo.id as destination_station_id,
            timestamp_seconds(cast(snapshot_epoch as bigint)) as collected_at,
            cast(dep:delay as int) as delay_seconds,
            cast(dep:delay as int) / 60.0 as delay_minutes,
            dep:vehicleinfo.type as train_type,
            nullif(dep:platform, '?') as platform,
            dep:platforminfo.normal = '0' as platform_changed,
            dep:canceled = '1' as canceled,
            dep:isextra = '1' as is_extra,
            _source_file as source_file,
            cast(`date` as date) as collection_date_utc
        from exploded
    )
select *
from typed
qualify
    row_number() over (
        partition by departure_station_id, vehicle_id, scheduled_at
        order by collected_at desc
    )
    = 1
