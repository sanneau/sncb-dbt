{{ config(materialized='table') }}
with
    exploded as (
        select
            `timestamp` as snapshot_epoch,
            explode(from_json(station, 'array<string>')) as s
        from {{ source('bronze', 'stations') }}
    ),
    typed as (
        select
            s:id as station_id,
            s:standardname as station_name,
            cast(s:locationx as double) as longitude,
            cast(s:locationy as double) as latitude,
            snapshot_epoch
        from exploded
    )
select
    station_id,
    station_name,
    longitude,
    latitude,
    {{ dbt_utils.generate_surrogate_key(['station_name', 'longitude', 'latitude']) }}
    as row_hash
from typed
qualify
    row_number() over (
        partition by station_id order by cast(snapshot_epoch as bigint) desc
    )
    = 1
