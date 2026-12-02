with
    date_range as (
        select
            unnest(
                generate_series(
                    cast(min(scheduled_at) at time zone 'Europe/Brussels' as date),
                    cast(max(scheduled_at) at time zone 'Europe/Brussels' as date),
                    interval 1 day
                )
            ) as jour
        from {{ ref("stg_departures") }}
    )
select
    cast(strftime('%Y%m%d', jour) as int) as date_key,
    cast(jour as date) as jour,
    isodow(jour) as num_jour_semaine,
    case when isodow(jour) in (6, 7) then true else false end as est_weekend,
    case
        when isodow(jour) in (6, 7) then 'weekend' else 'week'
    end as est_weekend_libelle,
    case
        when isodow(jour) = 1
        then 'Lundi'
        when isodow(jour) = 2
        then 'Mardi'
        when isodow(jour) = 3
        then 'Mercredi'
        when isodow(jour) = 4
        then 'Jeudi'
        when isodow(jour) = 5
        then 'Vendredi'
        when isodow(jour) = 6
        then 'Samedi'
        when isodow(jour) = 7
        then 'Dimanche'
    end as jour_semaine
from date_range
