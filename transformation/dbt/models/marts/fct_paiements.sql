-- membre retrouvé via facture -> abonnement
select
  {{ surrogate_key(['p.club_code', 'p.paiement_id']) }}   as paiement_key,
  {{ surrogate_key(['a.club_code', 'a.membre_id']) }}     as membre_key,
  {{ surrogate_key(['p.club_code']) }}                    as club_key,
  p.date_paiement                                         as date_key,
  p.montant,
  p.mode_paiement,
  p.type_mouvement,
  p.statut
from {{ ref('curated_paiements') }} p
join {{ ref('curated_factures') }} f
  on f.club_code = p.club_code and f.facture_id = p.facture_id
join {{ ref('curated_abonnements') }} a
  on a.club_code = f.club_code and a.abonnement_id = f.abonnement_id
