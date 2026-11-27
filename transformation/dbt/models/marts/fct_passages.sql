select
  {{ surrogate_key(['club_code', 'passage_id']) }}        as passage_key,
  {{ surrogate_key(['club_code', 'membre_id']) }}         as membre_key,
  {{ surrogate_key(['club_code']) }}                      as club_key,
  date_passage                                            as date_key,
  heure_entree,
  heure_sortie,
  time_diff(heure_sortie, heure_entree, minute)           as duree_minutes
from {{ ref('curated_passages') }}
