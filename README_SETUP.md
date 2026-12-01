# RDO Pro — configuração

O app agora funciona em dois modos:

- **Local:** histórico, autosave e exportações ficam no navegador.
- **Cloud:** login por e-mail e sincronização dos RDOs via Supabase.

## Ativar autenticação e nuvem

1. Crie um projeto no Supabase.
2. Abra o SQL Editor e execute [`SUPABASE_SCHEMA.sql`](./SUPABASE_SCHEMA.sql) ou aplique as migrações pela CLI.
3. Em Authentication, habilite o provedor Email.
4. Em Authentication > URL Configuration, defina o **Site URL** como `https://taupe-scone-0d51d9.netlify.app/` e adicione esse mesmo endereço em **Redirect URLs**.
5. No arquivo `di_rio_de_obra_rdo_profissional.html`, preencha `window.RDO_CONFIG` com a URL do projeto, a chave anon e a URL de retorno.
6. Publique novamente o HTML no Netlify ou Vercel.

```js
window.RDO_CONFIG = {
  supabaseUrl: 'https://SEU-PROJETO.supabase.co',
  supabaseAnonKey: 'SUA_CHAVE_ANON',
  authRedirectUrl: 'https://SEU-DOMINIO.com/'
};
```

Se o app for movido para a Vercel, troque as duas URLs do Supabase pelo domínio final da Vercel. Durante desenvolvimento, adicione também a URL local, por exemplo `http://localhost:3000/`.

A chave anon pode estar no frontend. A proteção dos dados depende das políticas RLS incluídas no schema: cada usuário só pode ler e alterar os próprios RDOs.

## O que já está implementado

- validação de campos essenciais e horários;
- autosave de rascunho com recuperação por até 7 dias;
- progresso de preenchimento;
- busca no histórico;
- exportação JSON e CSV;
- validação técnica antes de gerar PDF;
- rodapé de impressão com data e paginação;
- login, criação de conta, logout e sincronização opcional;
- fallback automático para o modo local quando a nuvem não está configurada.
- obras/projetos com seleção no RDO;
- gestão de membros cadastrados por e-mail com papéis por obra;
- status de fluxo: rascunho, enviado, aprovado e revisão solicitada;
- fila de sincronização quando o dispositivo fica offline;
- upload de fotos para o bucket privado `rdo-photos`;
- modelos locais reutilizáveis e métricas de aprovação no painel.
- manifest e service worker para instalação e uso offline básico no celular.

Para uma segunda etapa de produção, recomendo adicionar convite de membros por e-mail via Edge Function, trilha de auditoria imutável e assinatura eletrônica com provedor especializado.
