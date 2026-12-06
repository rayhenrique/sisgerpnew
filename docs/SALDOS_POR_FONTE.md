# Saldos por Fonte de Recurso

Em **Relatórios → Saldos por Fonte de Recurso**, informe o período e consulte. Clique no nome da fonte para abrir os lançamentos originais, a evolução mensal, a distribuição das despesas e os Planos de Ação relacionados quando habilitados.

## Dados e filtros

- Receitas e despesas usam os cadastros da hierarquia fonte, bloco, grupo e ação. O relatório reconhece a fonte quando `fonte_id` ou `source_id` aponta para uma categoria do tipo fonte e os dois campos, quando preenchidos, concordam.
- O grupo **Sem fonte** inclui referência ausente, divergente ou incompatível com o tipo fonte. O aviso conta esses lançamentos no recorte antes do filtro de saldo negativo. Filtrar por uma fonte cadastrada exclui naturalmente os lançamentos sem fonte. O relatório não infere vínculos por nomes e não altera históricos.
- O filtro de categoria aceita bloco, grupo ou ação pelos IDs explícitos dos lançamentos. O filtro de classificação restringe somente despesas. O filtro de Plano de Ação usa os vínculos já existentes e requer a configuração do módulo na aplicação e no banco.
- Os filtros de cadastro valem para saldo anterior, período e detalhamento. O filtro negativo seleciona as fontes cujo saldo calculado é menor que zero. O total geral agrega os grupos exibidos. O indicador de consumo geral é recalculado pelos totais, sem médias dos percentuais de cada fonte.

## Cálculo

| Indicador | Regra |
| --- | --- |
| Saldo anterior | Receitas menos despesas em datas anteriores à data inicial |
| Receitas e despesas do período | Soma por tipo com as duas datas inclusivas |
| Resultado do período | Receitas do período menos despesas do período |
| Saldo final gerencial | Saldo anterior mais resultado do período |
| Consumo | Despesas do período divididas pelo saldo anterior mais as receitas do período, em percentual com duas casas. Exibido quando a base é positiva |

Exemplo com saldo anterior de R$ 100,00, receitas de R$ 40,00 e despesas de R$ 70,00. O resultado é −R$ 30,00, o saldo final gerencial é R$ 70,00 e o consumo é 50,00%. Ao desmarcar **Incluir saldo anterior**, o relatório mostra saldo do período de −R$ 30,00 e consumo de 175,00%.

O saldo usa somente lançamentos registrados. O relatório não estima saldos que antecedem o histórico disponível. Os valores são gerenciais e não representam saldo bancário nem disponibilidade orçamentária legal.

## Detalhamento e exportação

A evolução mensal e a distribuição consideram os movimentos do período. Os lançamentos anteriores que compõem o saldo são identificados na listagem quando incluídos. A lista usa páginas de 25, com ordenação por data, tipo e ID. A consulta agrega todos os registros elegíveis no PostgreSQL com precisão decimal. Cada execução usa um snapshot único. Edições entre consultas ou entre duas páginas podem atualizar os resultados.

Impressão, PDF e Excel usam os filtros aplicados e incluem o resumo com total geral e os agregados da fonte aberta. A listagem paginada dos lançamentos originais fica disponível na tela. No Excel, os totais são exportados como texto formatado para preservar os centavos inclusive acima do limite de precisão numérica do Excel.

## Atualização e recuperação

- Em instâncias existentes, confirme a aplicação do Plano de Ação 1.1.0 e das migrations anteriores. Revise e execute manualmente `supabase/migrations/20261205150000_source_balances.sql` em uma transação no SQL Editor do projeto correto. A migration cria somente funções de leitura com privilégios do usuário e não altera dados. Registre a versão aplicada conforme o [fluxo de atualização](../deploy/ATUALIZACAO.md). O bootstrap já incorpora a migration.
- Atualize o artefato para 1.2.0 e consulte o relatório com um operador autorizado. Compare uma fonte e um recorte conhecidos com os lançamentos originais. Backup e Painel do Gestor continuam sujeitos às flags existentes.
- Se for preciso retornar ao artefato 1.1.0, preserve as funções de leitura e siga o [procedimento de recuperação](../deploy/RECUPERACAO.md). O artefato anterior não depende das funções novas.
