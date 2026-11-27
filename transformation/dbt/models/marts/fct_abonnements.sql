select
  {{ surrogate_key(['a.club_code', 'a.abonnement_id']) }} as abonnement_key,
  {{ surrogate_key(['a.club_code', 'a.membre_id']) }}     as membre_key,
  {{ surrogate_key(['a.club_code']) }}                    as club_key,
  {{ surrogate_key(['a.formule_id']) }}                   as formule_key,
  a.date_debut                                            as date_key,
  a.date_fin,
  a.statut,
  a.canal_vente,
  (a.statut = 'actif')                                    as is_active,
  f.prix_mensuel,
  r.date_resiliation,
  r.motif                                                 as motif_resiliation
from {{ ref('curated_abonnements') }} a
left join {{ ref('formules') }} f using (formule_id)
left join {{ ref('curated_resiliations') }} r
  on r.club_code = a.club_code and r.abonnement_id = a.abonnement_id
