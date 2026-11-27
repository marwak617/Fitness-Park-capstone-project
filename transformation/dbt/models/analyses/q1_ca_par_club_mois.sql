-- Q1 : chiffre d'affaires net (MAD) par club et par mois (remboursements déduits)
select c.club_nom,
       date_trunc(p.date_key, month) as mois,
       sum(p.montant)                as ca_net_mad
from {{ ref('fct_paiements') }} p
join {{ ref('dim_club') }} c using (club_key)
where p.statut = 'reussi'
group by 1, 2
order by 1, 2
