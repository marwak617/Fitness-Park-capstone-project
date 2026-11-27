with src as (
  select
    club_code,
    safe_cast(facture_id as int64)            as facture_id,
    safe_cast(abonnement_id as int64)         as abonnement_id,
    case when lower(trim(type_document)) in ('facture', 'avoir')
         then lower(trim(type_document)) else 'facture' end as type_document,
    safe_cast(date_facture as date)           as date_facture,
    safe_cast(montant_ht as numeric)          as montant_ht,
    safe_cast(tva as numeric)                 as tva,
    safe_cast(montant_ttc as numeric)         as montant_ttc,
    loaded_at
  from {{ source('fitness_landing', 'factures') }}
)
select * from src
where facture_id is not null
qualify row_number() over (partition by club_code, facture_id order by loaded_at desc) = 1
