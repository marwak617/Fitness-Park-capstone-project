{% snapshot snap_membres %}
{{ config(
    target_schema='fitness_snapshots',
    unique_key='snap_id',
    strategy='check',
    check_cols=['statut', 'ville'],
    invalidate_hard_deletes=True) }}
select club_code || '-' || cast(membre_id as string) as snap_id,
       club_code, membre_id, nom, prenom, ville, statut
from {{ ref('curated_membres') }}
{% endsnapshot %}
