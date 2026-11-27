with src as (
  select
    club_code,
    safe_cast(passage_id as int64)            as passage_id,
    safe_cast(membre_id as int64)             as membre_id,
    safe_cast(date_passage as date)           as date_passage,
    safe_cast(heure_entree as time)           as heure_entree,
    safe_cast(heure_sortie as time)           as heure_sortie,
    loaded_at
  from {{ source('fitness_landing', 'passages') }}
)
select * from src
where passage_id is not null
  and heure_sortie >= heure_entree            -- défensif : sortie avant entrée = ligne rejetée
qualify row_number() over (partition by club_code, passage_id order by loaded_at desc) = 1
