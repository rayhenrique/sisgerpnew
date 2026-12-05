# Plano de Ação

O módulo é complementar e single-tenant. Administradores e superadministradores ativos cadastram, editam e excluem planos. Operadores ativos acompanham planos, consultam relatórios e gerenciam vínculos. A RLS bloqueia contas inativas e perfis ausentes. As tabelas de planos, vínculos e histórico são independentes dos lançamentos.

Cada receita ou despesa pertence a no máximo um plano e entra pelo valor integral. Vincular pelo plano não transfere um lançamento já vinculado. Para trocar de plano, desvincule primeiro ou selecione outro plano na edição do lançamento. O formulário grava a alteração financeira e o vínculo na mesma transação. Sem alteração no campo, o formulário mantém o fluxo financeiro anterior e preserva eventual vínculo. Excluir um lançamento remove seu vínculo. Excluir um plano remove somente vínculos e conserva os lançamentos e o histórico. O período do plano é informativo. Os indicadores incluem todos os lançamentos vinculados, mesmo fora do período.

## Indicadores e relatórios

- Saldo gerencial = receitas vinculadas menos despesas vinculadas. Resultado negativo gera aviso. O saldo não representa saldo bancário ou disponibilidade orçamentária legal.
- Falta captar = meta menos receitas, com piso em zero. Sem meta, o indicador fica indisponível. O percentual de captação é indisponível quando a meta está ausente ou é zero.
- Consumo = despesas divididas pelas receitas vinculadas. Sem receitas, o percentual fica indisponível.
- A evolução usa o mês da data do lançamento, com a semântica atual de receitas e despesas. A distribuição agrupa por categoria e por classificação. Registros sem referência aparecem no grupo correspondente.
- Totais e agrupamentos são calculados em PostgreSQL com `numeric`. Listagens e histórico usam páginas de 25 itens. O relatório de impressão, PDF e Excel contém dados do plano, indicadores e totais agrupados.

## Implantação e recuperação

1. Aplique manualmente [20261205140000_action_plans.sql](../supabase/migrations/20261205140000_action_plans.sql) após as migrations de segurança e auditoria 1.0.7 e registre a versão aplicada. A migration só cria objetos do módulo. O bootstrap de projetos novos já inclui o esquema com o módulo suspenso.
2. Em cada município autorizado, ative o acesso direto no SQL Editor do projeto correto e defina `ENABLE_ACTION_PLANS=true` no ambiente do SISGERP. Reinicie a instância. As duas configurações começam desabilitadas.

   ```sql
   update sisgerp_private.action_plans_config set enabled = true where singleton;
   ```

3. Valide como administrador e operador. Confirme as rotas e o menu, vínculo com um lançamento existente, cálculo de saldo e exportação. Confirme os bloqueios para inativos. Backup e Painel do Gestor têm flags independentes e continuam desabilitados por padrão.
4. Para suspender, aplique o mesmo SQL com `enabled = false` e defina `ENABLE_ACTION_PLANS=false` antes de reiniciar. O ambiente bloqueia páginas e APIs do SISGERP. A configuração do banco bloqueia acessos diretos pela Data API. Mantenha ambas desligadas para suspensão completa. Preserve as tabelas e a migration ao voltar para a 1.0.7. Os lançamentos existentes continuam utilizáveis sem o módulo.

O teste SQL local usa os stubs de Auth e Storage, o bootstrap e `supabase/tests/action-plans.sql`. Homologue com JWT do Supabase e com as duas configurações habilitadas no ambiente descartável.
