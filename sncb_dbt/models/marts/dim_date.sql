with
    date_range as (
        select
            explode(
                sequence(
                    cast(
                        from_utc_timestamp(min(scheduled_at), 'Europe/Brussels') as date
                    ),
                    cast(
                        from_utc_timestamp(max(scheduled_at), 'Europe/Brussels') as date
                    ),
                    interval 1 day
                )
            ) as jour
        from {{ ref("stg_departures") }}
    )
select
    cast(date_format(jour, 'yyyyMMdd') as int) as date_key,
    cast(jour as date) as jour,
    extract(dayofweek_iso from jour) as num_jour_semaine,
    case
        when extract(dayofweek_iso from jour) in (6, 7) then true else false
    end as est_weekend,
    case
        when extract(dayofweek_iso from jour) in (6, 7) then 'weekend' else 'week'
    end as est_weekend_libelle,
    case
        when extract(dayofweek_iso from jour) = 1
        then 'Lundi'
        when extract(dayofweek_iso from jour) = 2
        then 'Mardi'
        when extract(dayofweek_iso from jour) = 3
        then 'Mercredi'
        when extract(dayofweek_iso from jour) = 4
        then 'Jeudi'
        when extract(dayofweek_iso from jour) = 5
        then 'Vendredi'
        when extract(dayofweek_iso from jour) = 6
        then 'Samedi'
        when extract(dayofweek_iso from jour) = 7
        then 'Dimanche'
    end as jour_semaine,
    cal.nom_ferie is not null as est_ferie,
    cal.nom_ferie,
    coalesce(cal.conge_scolaire_fr, false) as est_conge_scolaire_fr,
    coalesce(cal.conge_scolaire_nl, false) as est_conge_scolaire_nl
from date_range
left join {{ ref("belgian_calendar") }} as cal using (jour)
