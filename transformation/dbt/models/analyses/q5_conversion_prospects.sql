-- Q5 : conversion des prospects par source
select source,
       count(*)                                                                as nb_prospects,
       countif(statut = 'converti')                                            as nb_convertis,
       round(100 * safe_divide(countif(statut = 'converti'), count(*)), 1)     as pct_conversion
from {{ ref('curated_prospects') }}
group by 1
order by pct_conversion desc
