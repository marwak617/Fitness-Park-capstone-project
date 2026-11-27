with src as (
  select
    club_code,
    safe_cast(resiliation_id as int64)        as resiliation_id,
    safe_cast(abonnement_id as int64)         as abonnement_id,
    safe_cast(date_resiliation as date)       as date_resiliation,
    lower(trim(motif))                        as motif,
    loaded_at
  from {{ source('fitness_landing', 'resiliations') }}
)
select * from src
where resiliation_id is not null
qualify row_number() over (partition by club_code, resiliation_id order by loaded_at desc) = 1
