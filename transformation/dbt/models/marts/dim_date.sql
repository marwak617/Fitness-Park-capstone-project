select
  d                              as date_key,
  extract(year from d)           as annee,
  extract(month from d)          as mois,
  format_date('%Y-%m', d)        as annee_mois,
  extract(dayofweek from d)      as jour_semaine_num,   -- 1 = dimanche
  format_date('%A', d)           as jour_semaine
from unnest(generate_date_array('2022-01-01', '2027-12-31')) as d
