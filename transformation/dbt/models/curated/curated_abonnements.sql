with src as (
  select
    club_code,
    safe_cast(abonnement_id as int64)         as abonnement_id,
    safe_cast(membre_id as int64)             as membre_id,
    safe_cast(formule_id as int64)            as formule_id,
    safe_cast(date_debut as date)             as date_debut,
    safe_cast(date_fin as date)               as date_fin,
    case when lower(trim(statut)) in ('actif', 'expire', 'resilie')
         then lower(trim(statut)) else 'inconnu' end as statut,
    lower(trim(canal_vente))                  as canal_vente,
    loaded_at
  from {{ source('fitness_landing', 'abonnements') }}
)
select * from src
where abonnement_id is not null
qualify row_number() over (partition by club_code, abonnement_id order by loaded_at desc) = 1
