-- un remboursement est négatif, un paiement est positif
select paiement_key from {{ ref('fct_paiements') }}
where (type_mouvement = 'remboursement' and montant > 0)
   or (type_mouvement = 'paiement' and montant < 0)
