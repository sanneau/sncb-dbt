-- LEFT JOIN: a departure without weather yet stays visible, as 'unknown'.
select
    coalesce(w.precipitation_level, 'unknown') as precipitation_level,
    coalesce(w.temperature_level, 'unknown') as temperature_level,
    count(*) as number_of_departures,
    round(
        avg(dep.delay_minutes) filter (where not dep.canceled), 2
    ) as avg_delay_minutes,
    round(
        100
        * count(*) filter (where dep.delay_seconds = 0 and not dep.canceled)
        / nullif(count(*) filter (where not dep.canceled), 0),
        2
    ) as on_time_percentage,
    count(*) filter (where dep.canceled) as number_of_cancellations
from {{ ref('fct_departures') }} as dep
left join {{ ref('dim_weather') }} as w on dep.weather_key = w.weather_key
group by
    coalesce(w.precipitation_level, 'unknown'), coalesce(w.temperature_level, 'unknown')
