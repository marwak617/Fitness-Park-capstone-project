-- Q2 : taux de résiliation par club et par formule
select c.club_nom, f.libelle,
       count(*)                                                              as nb_abonnements,
       countif(a.statut = 'resilie')                                         as nb_resilies,
       round(100 * safe_divide(countif(a.statut = 'resilie'), count(*)), 1)  as pct_resiliation,
       round(100 * count(*) / sum(count(*)) over (), 1)                      as pct_du_total
from {{ ref('fct_abonnements') }} a
join {{ ref('dim_club') }} c using (club_key)
join {{ ref('dim_formule') }} f using (formule_key)
group by 1, 2
order by pct_resiliation desc
