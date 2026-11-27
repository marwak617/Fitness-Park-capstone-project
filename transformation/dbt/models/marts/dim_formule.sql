select {{ surrogate_key(['formule_id']) }} as formule_key,
       formule_id, libelle, duree_mois, prix_mensuel
from {{ ref('formules') }}
