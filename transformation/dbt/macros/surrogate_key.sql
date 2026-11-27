{# Hash stable : même (club, id) -> même clé, d'un run à l'autre #}
{% macro surrogate_key(cols) -%}
to_hex(md5(concat(
  {%- for c in cols -%}
    coalesce(cast({{ c }} as string), '_null_'){% if not loop.last %}, '|', {% endif %}
  {%- endfor -%}
)))
{%- endmacro %}
