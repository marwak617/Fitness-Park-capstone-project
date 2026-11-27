-- Q3 : passages par club, jour de semaine et tranche horaire
select c.club_nom, d.jour_semaine,
       case when extract(hour from p.heure_entree) < 12 then 'matin'
            when extract(hour from p.heure_entree) < 18 then 'apres-midi'
            else 'soir' end                    as tranche,
       count(*)                                as nb_passages,
       round(avg(p.duree_minutes), 0)          as duree_moyenne_min
from {{ ref('fct_passages') }} p
join {{ ref('dim_club') }} c using (club_key)
join {{ ref('dim_date') }} d using (date_key)
group by 1, 2, 3
order by 1, nb_passages desc
