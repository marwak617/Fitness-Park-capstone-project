with src as (
  select
    club_code,
    safe_cast(prospect_id as int64)           as prospect_id,
    initcap(trim(nom))                        as nom,
    initcap(trim(prenom))                     as prenom,
    lower(trim(email))                        as email,
    lower(trim(source))                       as source,
    safe_cast(date_creation as date)          as date_creation,
    case when lower(trim(statut)) in ('nouveau', 'contacte', 'converti', 'perdu')
         then lower(trim(statut)) else 'nouveau' end as statut,
    loaded_at
  from {{ source('fitness_landing', 'prospects') }}
)
select * from src
where prospect_id is not null
qualify row_number() over (partition by club_code, prospect_id order by loaded_at desc) = 1
