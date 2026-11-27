select {{ surrogate_key(['club_code']) }} as club_key, club_code, club_nom, ville
from {{ ref('clubs') }}
