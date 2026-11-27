with src as (
  select
    club_code,
    safe_cast(membre_id as int64)             as membre_id,
    trim(civilite)                            as civilite,
    initcap(trim(nom))                        as nom,
    initcap(trim(prenom))                     as prenom,
    safe_cast(date_naissance as date)         as date_naissance,
    lower(trim(email))                        as email,
    trim(telephone)                           as telephone,
    initcap(trim(ville))                      as ville,
    safe_cast(date_inscription as date)       as date_inscription,
    case when lower(trim(statut)) in ('actif', 'inactif', 'resilie')
         then lower(trim(statut)) else 'inconnu' end as statut,
    loaded_at
  from {{ source('fitness_landing', 'membres') }}
)
select * from src
where membre_id is not null
qualify row_number() over (partition by club_code, membre_id order by loaded_at desc) = 1
