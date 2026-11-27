-- aucune ligne ne doit sortir : date_fin >= date_debut
select abonnement_key from {{ ref('fct_abonnements') }}
where date_fin < date_key
