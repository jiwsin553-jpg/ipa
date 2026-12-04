# Bzn Water

**Sua hidratação. Seu ritmo.**

Aplicativo iOS nativo de hidratação inteligente, feito para quem treina musculação e bebe volumes altos de água ao longo do dia. Planejamento recalculado em tempo real, notificações locais, widget, Live Activity e histórico completo — tudo offline, sem login.

- **Plataforma:** iOS 16.0+
- **Stack:** Swift 5 (Xcode 15+), SwiftUI, MVVM, Core Data, Swift Charts, WidgetKit, ActivityKit, UserNotifications, App Intents
- **Idioma:** Português do Brasil
- **Unidades:** mL e litros

---

## 1. Como abrir o projeto

1. Instale o **Xcode 15** (ou superior) em um Mac.
2. Abra `BznWater.xcodeproj`.
3. Selecione o target **BznWater**.
4. Em **Signing & Capabilities**:
   - escolha seu **Team**;
   - confirme o bundle id (`com.bzn.water`) ou troque por um seu;
   - confirme o App Group `group.com.bzn.water` (necessário para o widget).
5. Faça o mesmo no target **BznWaterWidget** (mesmo Team, bundle id `com.bzn.water.widget`, mesmo App Group).
6. Escolha um simulador ou iPhone e rode com `⌘R`.

### Requisitos de assinatura para iPhone físico
- Conta Apple Developer (gratuita serve para testes locais; 7 dias por build).
- Um **App Group** registrado no portal com o identificador `group.com.bzn.water` (ou edite os dois `.entitlements` com o seu).

> O projeto compila no simulador sem Team. Live Activity pode ficar limitada no simulador; o restante funciona.

---

## 2. Estrutura

```
BznWater/
  App/           entry point, RootView, router
  Core/          tema, formatadores, paleta
  Models/        AppSettings, HydrationPlan, slot/status types
  Services/      HydrationPlanner, NotificationService, WaterLogService, Live Activity, hápticos
  Persistence/   Core Data programático (WaterEntry, DayRecord)
  ViewModels/    AppModel (fonte única de verdade)
  Views/         Dashboard, Planejamento, Treino, Histórico, Perfil, Onboarding, Settings, Pets
  Shared/        ponte do widget + atributos da Live Activity
  AppIntents/    atalhos da Siri
  Resources/     Asset Catalog, logos, ícone 1024 e GIFs dos pets
  Support/       Info.plist e entitlements
BznWaterWidget/  widget (home + lock screen) e Live Activity / Dynamic Island
BznWaterTests/   testes do algoritmo de distribuição
```

### Persistência
Core Data com modelo criado em código (`PersistenceController`), sem `.xcdatamodeld` para evitar drift de schema. Duas entidades:

- `WaterEntry` — cada registro (volume, data, origem).
- `DayRecord` — snapshot do dia (meta, consumido, treino, conclusão).

Configurações ficam em `UserDefaults` como JSON (`AppSettings`), compatível com iOS 16.

---

## 3. O algoritmo de distribuição

`HydrationPlanner` é puro, determinístico e testável. Recebe meta, volume já consumido, horário de acordar, limite, garrafa, passo preferido, descanso e janela de treino.

Regras:

1. O plano sempre começa em `max(agora, horário em que acordou)` — nada é fixo.
2. O volume já consumido é **subtraído**, nunca apagado nem redistribuído.
3. O volume restante é limitado pela capacidade segura do tempo restante: `minutos/60 × 900 mL/h`.
4. Se o tempo não permite concluir a meta com segurança, o app **limita o plano** e mostra um aviso sem incentivar compensação.
5. Cada janela de consumo fica entre 10 e 90 minutos e nunca ultrapassa 1.000 mL por etapa.
6. As janelas são distribuídas até o limite, com descanso configurável, e o volume é arredondado sem perder mililitros.
7. O último horário nunca passa do limite configurado.

Ao registrar, editar, excluir, pular ou acordar, `AppModel.rebuildPlan` recalcula do instante atual e reescreve a fila de notificações.

### Exemplo
Meta 4.000 mL, acordou 11h, limite 23h, passo 500 mL, descanso 30 min → 8 etapas de 500 mL, começando 11h, com intervalos de ~30 min entre as janelas e término antes das 23h.

---

## 4. Funcionalidades implementadas (sem botões fictícios)

- **Onboarding** em 5 etapas (nome, meta, garrafa, horários, treino, tema, notificações), com a marca oficial.
- **Dashboard** com anel d'água animado, progresso, restante, status, ritmo do dia, cronômetros e atalhos (+100/+250/+500, garrafa, valor personalizado).
- **Edição e exclusão** de registros, com desfazer.
- **Modo hidratação ativa** e **modo descanso** com contagem regressiva e próxima etapa.
- **Timeline diária** com status (concluída, em andamento, intervalo, pendente, não concluída) e fases de treino.
- **Modo musculação**: dias, frequência, horário e duração; a meta diária continua única e fixa, e o treino apenas reorganiza a distribuição pré/durante/pós.
- **Ritmo do dia**: compara o consumido com o esperado para o horário, sem cobranças.
- **Resumo pós-treino** com o volume consumido dentro da janela do treino.
- **Recálculo automático** em todos os eventos e ao voltar do background.
- **Notificações locais** (início de etapa, aviso de antecedência, fim de etapa, fim de intervalo, marcos 25/50/75/100%) com reagendamento completo a cada mudança, som próprio `BznDrop.wav`, janela de silêncio, pausa por 1/2/12 h e ações rápidas ("Registrar 250 mL", "Silenciar 2 h").
- **Histórico** com gráficos Swift Charts, calendário de intensidade, média, total, taxa de conclusão, sequência, treino × descanso, horas de maior consumo e **semana em revista**.
- **Widget** pequeno/médio + tela bloqueada, com estilo escolhível (progresso ou próximo gole), virada de dia automática e botão interativo de registro no iOS 17+.
- **Live Activity** e **Dynamic Island** em iOS 16.1+.
- **Atalhos da Siri**: registrar água, abrir planejamento, abrir treino e pausar lembretes.
- **8 pets animados** no Perfil (panda, coelhinho, gatinho, cachorrinho, urso polar, pinguim, raposa azul e raposa), com variantes clara/escura, cache, pausa em background e respeito a Reduce Motion.
- **Configurações** completas, exportação CSV e exclusão de dados.
- **Backup completo** em JSON (histórico + ajustes) com **restauração** por seletor de arquivos.
- **Sequência de dias** que bateram a meta, exibida no Perfil.
- **Versão e build** visíveis no Perfil (ex.: `v1.4 (5)`).
- **Acessibilidade**: Dynamic Type, VoiceOver nos controles principais, contraste adequado.

### Novidades da versão 1.4

- **Apple Saúde removido por completo** (leitura, escrita, permissões, entitlement e textos).
- **Meta única**: acabaram peso, intensidade e metas separadas de treino/descanso. A meta é sempre ≥ 4.000 mL e nunca é reduzida por migração.
- **Identidade visual oficial**: novo ícone azul-marinho, logos transparente/branco, tela de lançamento com `LaunchLogo` e fundo adaptável.
- **8 pets animados** no Perfil, com escolha persistida e animações leves em loop.
- **Ritmo do dia** e **resumo pós-treino**.
- **Semana em revista** no Histórico, com média, metas, tendência e melhor dia.
- **Widget interativo** (iOS 17+) e fila de registros no App Group.
- **Ações de notificação** e **pausa programada** dos lembretes.
- **Atalhos Siri** adicionais: abrir treino e pausar lembretes.
- **Virada de dia mais segura**, com snapshots de dias fechados e uma única fonte de registros (`WaterLogService`).

### Novidades da versão 1.3

- **Descanso respeitado**: ao concluir uma etapa, o app mostra o intervalo e não inicia outra hidratação na hora.
- Etapas concluídas não voltam a aparecer como ativas ao registrar um gole.
- Os horários das etapas ficam estáveis; apenas o volume restante é redistribuído.
- Janelas perdidas empurram o volume para as etapas seguintes, sem cobrar compensação.
- **Meta de treino opcional**: desligada por padrão, não aumenta mais a meta diária sem o usuário escolher no Treino.
- Notificação de fim de janela mais clara (não afirma que a etapa foi concluída).

### Novidades da versão 1.2

- Ícone com variantes **escura** e **tingida** para o iOS 18.
- Widget configurável: **Progresso** (anel) ou **Próximo gole** (horário e volume), ajustável no Perfil.
- Widget agora atualiza na virada do dia e inclui o tamanho retangular da tela bloqueada.
- Sequência de dias e versão/build no Perfil.
- Feedback claro quando um backup ou exportação falha.
- Ajustes de contraste e sombra no tema claro.
- Mais rótulos de VoiceOver nos atalhos de registro.

### Novidades da versão 1.1

- Tema reformulado: fundo com luz ambiente, cartões com borda em gradiente, sombras mais suaves e anel com halo.
- Ícone novo: gota com gradiente, brilho especular, ondas de fundo e monograma.
- Horário de acordar corrigido: respeita o valor escolhido e não volta mais para meia-noite.
- Menos ruído: o app só avisa quando há algo relevante (tempo insuficiente, limite, backup), em vez de confirmar cada ajuste.
- Textos redundantes removidos do Dashboard e do Perfil.
- Backup/restauração para atualizar ou reinstalar sem perder o histórico.

---

## 5. Testes

O target `BznWaterTests` cobre 23 testes:

- acordar cedo e acordar tarde;
- meta parcialmente concluída;
- consumo antecipado/atrasado (via `apply`);
- descanso preservado após concluir uma etapa;
- registro parcial mantendo a janela da etapa;
- excesso de consumo reduzindo as etapas futuras sem perder a meta;
- janela perdida empurrando o volume para as próximas;
- meta única independente do dia de treino;
- migração de metas antigas sem reduzir o alvo e mínimo de 4 L;
- escolha de pet persistida e pausa de notificações;
- limite já passado;
- tempo insuficiente (plano limitado com segurança);
- meta concluída;
- dia de treino × descanso;
- fases pré/durante/pós-treino;
- horário limite configurado;
- backup JSON (ida e volta) e compatibilidade de ajustes antigos.

Rode com `⌘U` após selecionar um simulador iOS 16+.

### Checklist manual (recomendado)
1. Fechar e reabrir o app → dados e plano permanecem.
2. Reiniciar o iPhone → cronômetros derivam de datas persistidas.
3. Mudar o fuso do aparelho → horários são recalculados a partir das datas absolutas.
4. Desativar notificações → app continua funcional e informa o estado.
5. Modo avião → tudo funciona (100% offline).
6. Registrar 2 L de uma vez → app alerta que o restante será redistribuído com segurança.

---

## 6. Build e `.ipa`

O `.ipa` **não pode ser gerado neste ambiente** (Windows, sem Xcode). O caminho para produzi-lo:

### Opção A — Xcode (recomendado)
1. Abra o projeto, selecione **Any iOS Device (arm64)**.
2. `Product → Archive`.
3. No Organizer, **Distribute App → Development/Ad Hoc/TestFlight**.
4. Xcode exporta o `.ipa` assinado.

### Opção B — linha de comando
```bash
xcodebuild -project BznWater.xcodeproj \
  -scheme BznWater \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/BznWater.xcarchive \
  archive

xcodebuild -exportArchive \
  -archivePath build/BznWater.xcarchive \
  -exportPath build/ipa \
  -exportOptionsPlist ExportOptions.plist
```

Também há um atalho para Mac:

```bash
TEAM_ID=SEU_TEAM_ID bash tools/build_ipa.sh
# ou, para Ad Hoc:
TEAM_ID=SEU_TEAM_ID METHOD=ad-hoc bash tools/build_ipa.sh
```

### Opção C — macOS na nuvem (GitHub Actions)

Dois workflows prontos em `.github/workflows/`:

| Workflow | Arquivo | Precisa de conta Apple? | Resultado |
| --- | --- | --- | --- |
| **iOS Build** | `ios.yml` | Não | Testes no simulador + `BznWater-unsigned.ipa` |
| **iOS Signed IPA** | `ios-signed.yml` | Sim (Developer Program) | `BznWater-signed.ipa` instalável |

#### C.1 — Enviar o projeto para o GitHub

O repositório já está inicializado e com o commit inicial feito. Basta criar um repositório vazio no GitHub e enviar:

```bash
git remote add origin https://github.com/SEU_USUARIO/BznWater.git
git push -u origin main
```

#### C.2 — IPA não assinado (sem conta Apple)

1. Abra **Actions → iOS Build → Run workflow**.
2. Aguarde o job `Unsigned IPA (device)`.
3. Baixe o artefato **`BznWater-unsigned-ipa`**.

Esse IPA compila com o SDK real da Apple e prova que o projeto está correto. Ele **não instala direto**: assine no seu PC com **Sideloadly** ou **AltStore** usando seu Apple ID (grátis, validade de 7 dias; pago, 1 ano).

> Limitação do Apple ID gratuito: App Groups não são permitidos, então o widget e a Live Activity podem não sincronizar. O app principal funciona normalmente.

#### C.3 — IPA assinado (conta Apple Developer)

A assinatura usa **App Store Connect API Key**: o runner baixa/cria os provisioning profiles automaticamente, inclusive do widget.

Antes, no seu Mac (ou pedindo a alguém com Mac):
1. **Xcode → Settings → Accounts → Manage Certificates → + → Apple Distribution** (ou Apple Development).
2. No **Keychain Access**, exporte o certificado como `.p12` com senha.
3. Em **App Store Connect → Users and Access → Integrations → App Store Connect API**, crie uma chave com papel **App Manager** e baixe o `AuthKey_XXXXXXXXXX.p8`.

Gere os base64:

```bash
base64 -i Certificado.p12 | pbcopy          # BUILD_CERTIFICATE_BASE64
base64 -i AuthKey_XXXXXXXXXX.p8 | pbcopy    # ASC_PRIVATE_KEY_BASE64
```

Cadastre em **Settings → Secrets and variables → Actions → New repository secret**:

| Secret | Valor |
| --- | --- |
| `BUILD_CERTIFICATE_BASE64` | `.p12` em base64 |
| `P12_PASSWORD` | senha do `.p12` |
| `TEAM_ID` | Team ID (10 caracteres) |
| `ASC_KEY_ID` | Key ID da API Key |
| `ASC_ISSUER_ID` | Issuer ID da API Key |
| `ASC_PRIVATE_KEY_BASE64` | `.p8` em base64 |
| `KEYCHAIN_PASSWORD` | (opcional) senha do keychain temporário |

Depois: **Actions → iOS Signed IPA → Run workflow** e escolha o método:
- `development` — instala em iPhones registrados no seu perfil;
- `ad-hoc` — distribuição por UDID;
- `app-store` — envio para TestFlight/App Store.

O artefato **`BznWater-signed-ipa`** contém o `.ipa` e o `SHA256.txt`.

#### C.4 — Resultado já gerado

O workflow **iOS Build** rodou com sucesso no macOS da nuvem:

- Run: <https://github.com/jiwsin553-jpg/ipa/actions/runs/47359079819>
- Testes do `HydrationPlanner`: **aprovados** (23 testes)
- Versão no bundle: **1.4 (5)**, iOS 16.0+, app e widget
- App compilado para `iphoneos` (arm64), widget embutido em `PlugIns/BznWaterWidget.appex`
- 16 GIFs dos pets empacotados em `Pets/` e Asset Catalog com as novas logos
- `BznWater-unsigned.ipa` gerado (6.646.367 bytes, ≈ 6,6 MB)

SHA-256:

```
b2b48bbade550bf045185d9c9857ae1acaf0182347cf8859625f93a4c556470e
```

O arquivo fica em `dist/BznWater-unsigned.ipa` após o download do artefato **`BznWater-unsigned-ipa`**. Para instalar, assine com o **Sideloadly**:

1. Instale o Sideloadly no PC e conecte o iPhone por USB.
2. Arraste `BznWater-unsigned.ipa` para o Sideloadly.
3. Informe seu Apple ID, clique em **Start** e aguarde.
4. No iPhone: **Ajustes → Geral → VPN e Gerenciamento de Dispositivos** e confie no perfil.
5. Se o app não abrir (conta grátis), ative o **Modo de Desenvolvedor** em Ajustes → Privacidade e Segurança.

`ExportOptions.plist` já está incluído no repositório — troque `SEU_TEAM_ID` pelo seu Team ID antes de exportar:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>ad-hoc</string>
  <key>teamID</key><string>SEU_TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
  <key>stripSwiftSymbols</key><true/>
  <key>compileBitcode</key><false/>
</dict>
</plist>
```

Para instalar no iPhone: assinatura de desenvolvedor/Ad Hoc com o UDID do aparelho registrado, ou TestFlight. Sem assinatura válida o iOS não instala — não existe contorno legítimo para isso.

---

## 7. Ícone e marca

Os masters oficiais ficam em `Design/Brand/`:

- `bzn_water_azul_marinho.png` → `AppIcon` oficial 1024×1024 opaco;
- `bzn_water_transparente.png` → `BrandLogo` e `LaunchLogo` (UI adaptável e launch screen);
- `bzn_water_branco.png` → `BrandLogoLight`, usado apenas sobre superfícies brancas no modo claro.

A tela de lançamento usa `LaunchBackground` (claro `#F1F5FA`, escuro `#071525`) e `LaunchLogo`. O Asset Catalog aponta para um único AppIcon 1024, no formato *Single Size*; o iOS deriva os tamanhos e variantes.

O som de notificação `BznDrop.wav` é gerado por `tools/make_sound.ps1` (plop de água + sino curto, 0,75 s, PCM 16-bit).

Para regerar as imagens e o som:
```powershell
powershell -ExecutionPolicy Bypass -File tools/make_brand_assets.ps1
powershell -ExecutionPolicy Bypass -File tools/make_sound.ps1
```

---

## 8. Segurança e escopo

O app não incentiva consumo excessivo, não pune metas não concluídas e não compensa atrasos de uma vez. O limite de 900 mL/h é conservador e o planejamento avisa quando o tempo é insuficiente. A meta é única, definida pelo usuário e nunca calculada por peso. O Bzn Water organiza a rotina; não substitui orientação médica.

---

## 9. Compatibilidade iOS 16

| Recurso | iOS mínimo | Fallback |
|---|---|---|
| SwiftUI, Charts, Core Data | 16.0 | — |
| Widgets (home + lock screen) | 16.0 | — |
| Live Activity / Dynamic Island | 16.1 | desativado abaixo de 16.1 |
| App Intents / Siri | 16.0 | — |
| Botão interativo no widget | 17.0 | widget somente leitura em 16.x |
| `containerBackground` do widget | 17.0 | `background` em 16.x |

Nenhuma API de iOS 17 é usada sem checagem de disponibilidade.
