select
    {{ dbt_utils.generate_surrogate_key(['station_id', 'weather_hour']) }}
    as weather_key,
    station_id,
    weather_hour,
    temperature_c,
    precipitation_mm,
    snowfall_cm,
    wind_gusts_kmh,
    case
        when snowfall_cm > 0
        then 'snow'
        when precipitation_mm >= 1
        then 'rain'
        when precipitation_mm >= 0.1
        then 'light rain'
        when precipitation_mm >= 0
        then 'dry'
        else 'unknown'
    end as precipitation_level,
    case
        when temperature_c < 0
        then 'freezing'
        when temperature_c >= 0
        then 'above zero'
        else 'unknown'
    end as temperature_level
from {{ ref('stg_weather') }}
