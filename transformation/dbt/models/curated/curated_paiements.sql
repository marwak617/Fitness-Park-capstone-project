with src as (
  select
    club_code,
    safe_cast(paiement_id as int64)           as paiement_id,
    safe_cast(facture_id as int64)            as facture_id,
    safe_cast(date_paiement as date)          as date_paiement,
    safe_cast(montant as numeric)             as montant,
    lower(trim(mode_paiement))                as mode_paiement,
    case when lower(trim(type_mouvement)) in ('paiement', 'remboursement')
         then lower(trim(type_mouvement)) else 'paiement' end as type_mouvement,
    case when lower(trim(statut)) in ('reussi', 'echoue', 'en_attente')
         then lower(trim(statut)) else 'inconnu' end as statut,
    loaded_at
  from {{ source('fitness_landing', 'paiements') }}
)
select * from src
where paiement_id is not null
qualify row_number() over (partition by club_code, paiement_id order by loaded_at desc) = 1
