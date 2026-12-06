# Changelog

## 1.2.1

### Correções

- Corrigido o acesso ao relatório de saldos por fonte de recurso pela central de Relatórios.

## 1.2.0

### Funcionalidades

- Consulte saldos, receitas e despesas por fonte de recurso, com filtros e exportação do relatório.

### Interno

- Valida as permissões dos arquivos de login antes de iniciar o build na VPS.

## 1.1.0

### Funcionalidades

- Onde estiver habilitado, o Plano de Ação reúne metas, receitas e despesas vinculadas e permite acompanhar a execução em gráficos e relatórios.

## 1.0.7

### Melhorias

- Na auditoria, administradores podem identificar a origem dos registros de alterações financeiras.

### Interno

- Registra alterações financeiras e seus autores na mesma transação e protege o histórico de auditoria.
- Mantém os comandos operacionais disponíveis em novos logins Bash e documenta a correção segura das permissões do HOME.

## 1.0.6

### Interno

- Padroniza a instalação de instâncias, a preparação do Supabase e os comandos operacionais na VPS.

## 1.0.5

### Interno

- Restringe alterações de privilégios e o acesso a perfis, arquivos de relatórios e dados de backup.

## 1.0.4

### Interno

- Suspende preventivamente backup, restauração, agendamentos e retenção no SISGERP.

## 1.0.3

### Interno

- Desativa temporariamente o Painel do Gestor por padrão e mantém a reativação por instância.

## 1.0.2

### Interno

- Atualiza dependências afetadas por alertas de segurança e substitui a biblioteca de exportação XLSX.
- Desativa a limpeza de dados legada da migration 0015, preservando seu identificador.

## 1.0.1

### Interno

- Padroniza a instalação, a atualização e a reversão do SISGERP em VPS.

## 1.0.0

### Funcionalidades

- Confira o que mudou no SISGERP em Novidades do sistema e veja a versão atual no menu lateral.

### Interno

- Baseline do SISGERP para o versionamento oficial. O histórico anterior permanece no Git.
