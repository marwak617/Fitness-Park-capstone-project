-- Q4 : top 10 des clubs par revenu récurrent mensuel (abonnements actifs x prix mensuel)
select c.club_nom,
       countif(a.is_active)                              as abonnements_actifs,
       sum(if(a.is_active, a.prix_mensuel, 0))           as mrr_mad
from {{ ref('fct_abonnements') }} a
join {{ ref('dim_club') }} c using (club_key)
group by 1
order by mrr_mad desc
limit 10
