select * from (select count(*) as n from {{ ref('dim_club') }}) where n != 13
