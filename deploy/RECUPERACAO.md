# Diagnóstico e recuperação

```bash
sisgerp-status
sisgerp-logs
sisgerp-logs --follow
sisgerp-logs --service
sisgerp-restart
```

O log operacional pertence à instância. O journal usa as permissões existentes do usuário. O restart mantém o artefato ativo, usa apenas a autorização sudo da unit configurada e verifica PID, diretório, porta e healthcheck HTTP/JSON.

Para voltar a um artefato disponível, confirme a compatibilidade com o estado atual do banco e execute `sisgerp-rollback` para o anterior ou `sisgerp-rollback <ID>` para um destino revisado. O comando exige confirmação e bloqueia versões anteriores à 1.0.5. Um rollback do aplicativo preserva as migrations já aplicadas. Se não houver versão segura e compatível, mantenha a instância em manutenção e prepare uma correção para frente.

Falha de build preserva o artefato ativo. Uma falha de ativação devolve erro mesmo quando a recuperação previamente autorizada funciona. Se a compatibilidade não foi confirmada, confira o estado e os logs antes de qualquer intervenção manual. Evite retirar políticas de segurança como forma de recuperar a aplicação.
