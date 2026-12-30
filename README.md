# WolfCal

App de calendário e tarefas para **Windows** e **Android**, feita em Flutter,
com sincronização através do Supabase.

- **Calendário** e **Tarefas** são duas áreas separadas da mesma app.
- Calendário: os eventos aparecem dentro de cada dia e as semanas crescem
  conforme o número de eventos. Arrastar um evento para outro dia pergunta se
  é para mover ou copiar (no Android, com toque longo).
- Tarefas: vista em Lista ou em Timeline (uma coluna por dia, percorrível).
- Funciona offline: tudo é gravado no dispositivo e enviado quando há rede.
- As alterações aparecem no outro dispositivo em tempo real.

## 1. Preparar o Supabase (uma vez)

1. Cria um projeto gratuito em <https://supabase.com>.
2. Em **SQL Editor**, cola e corre o conteúdo de [`supabase/schema.sql`](supabase/schema.sql).
3. Cria o utilizador em **Authentication → Users → Add user**.
4. Em **Authentication → Sign In / Providers**, desliga "Allow new users to
   sign up": a chave da app é pública e assim mais ninguém cria conta.
5. Para a recuperação da palavra-passe: o Supabase só envia emails para
   endereços da equipa (Organization → Team), a não ser que configures um
   SMTP próprio. O link do email abre uma página com erro (localhost), porque a
   app não tem página web: cola na app o link ou o endereço dessa página. Se
   puderes editar o modelo "Reset password", põe `{{ .Token }}` para receberes
   um código.

## 2. Correr / compilar

É preciso o [Flutter](https://docs.flutter.dev/get-started/install). Para
Windows é também preciso o Visual Studio com "Desktop development with C++";
para Android, o Android Studio.

O URL e a chave pública do projeto Supabase já estão em `lib/config.dart`.

```bash
flutter run -d windows
```

```bash
flutter build windows --release
```

```bash
flutter build apk --release
```

- Windows: o resultado fica em `build/windows/x64/runner/Release/` (copia a pasta inteira).
- Android: `build/app/outputs/flutter-apk/app-release.apk` (instala no telemóvel).

### Sem instalar nada

- **Instalador de Windows e APK**: em Actions → `build` → Run workflow. No fim
  é criada uma Release com `WolfCal-Setup.exe` e `WolfCal.apk`. Correr um
  instalador mais recente atualiza a versão instalada, mantendo os dados.

## Assinatura da app Android

O APK é assinado com uma chave própria, para que cada versão nova se instale
por cima da anterior. A chave **não** está no repositório: o workflow lê-a de
quatro segredos (Settings → Secrets and variables → Actions):

| Segredo | Conteúdo |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | o ficheiro `.jks` em base64 |
| `ANDROID_KEYSTORE_PASSWORD` | palavra-passe do ficheiro |
| `ANDROID_KEY_ALIAS` | alias da chave |
| `ANDROID_KEY_PASSWORD` | palavra-passe da chave |

Guarda uma cópia da chave fora do GitHub: sem ela não há atualizações.

## Como funciona a sincronização

- Cada alteração é gravada localmente e marcada como pendente.
- Ao sincronizar, a app descarrega o estado do servidor, funde-o com o local
  e envia as alterações pendentes. Em conflito ganha a alteração mais recente.
- Eliminações são lógicas (`deleted_at`) para se propagarem; são limpas ao fim de 30 dias.
- O ícone da nuvem no canto superior direito mostra o estado; tocar força a sincronização.

## Estrutura

| Ficheiro | Conteúdo |
| --- | --- |
| `lib/models.dart` | `Event` e `Task` |
| `lib/store.dart` | Dados locais + algoritmo de sincronização |
| `lib/supabase_sync.dart` | Ligação ao Supabase (sessão, tempo real) |
| `lib/training.dart` | Recomendação de treinos (regras) |
| `lib/screens/` | Ecrãs: login, calendário, tarefas, editores |
| `supabase/schema.sql` | Tabelas e regras de segurança |
| `test/` | Testes da sincronização (`flutter test`) |
