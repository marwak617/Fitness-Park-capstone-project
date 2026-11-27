select
  {{ surrogate_key(['club_code', 'membre_id']) }} as membre_key,
  club_code, membre_id, civilite, nom, prenom, date_naissance, ville, date_inscription, statut
from {{ ref('curated_membres') }}
