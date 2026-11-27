{% snapshot snap_abonnements %}
{{ config(
    target_schema='fitness_snapshots',
    unique_key='snap_id',
    strategy='check',
    check_cols=['statut', 'formule_id', 'date_fin'],
    invalidate_hard_deletes=True) }}
select club_code || '-' || cast(abonnement_id as string) as snap_id,
       club_code, abonnement_id, membre_id, formule_id, date_debut, date_fin, statut
from {{ ref('curated_abonnements') }}
{% endsnapshot %}
