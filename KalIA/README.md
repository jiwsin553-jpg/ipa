# Kal IA

Controle sua alimentação. Transforme seu físico.

Aplicativo nativo em Swift e SwiftUI para iPhone, em português do Brasil, com alvo mínimo iOS 16. O identificador é **com.kal.ia**. O aplicativo funciona sem cadastro e guarda perfil, registros, planos e fotos no dispositivo.

## Uso

| Seção | Recursos |
| --- | --- |
| Hoje | Energia e macros, data do diário, refeições, próxima refeição planejada e tendência de peso |
| Diário | Catálogo offline, códigos EAN/UPC, leitura de rótulos, foto de referência, cadastro manual, edição, duplicação, cópia e favoritos |
| Plano | Planejamento diário e semanal, ajuste de horários, substituição de ingredientes, receitas e lista de compras |
| Evolução | Gráficos Swift Charts, média móvel, comparação de períodos, medidas, fotos locais e anotações de treino |
| Mais | Perfil e metas, Bzn Coach, notificações, temas, conquistas, backup, CSV, restauração e bloqueio |

O motor nutricional é independente das telas. As metas iniciais usam Mifflin–St Jeor, o fator de atividade e o objetivo informado. Treinos fazem parte da estimativa de atividade. O cálculo usa 4 kcal por grama de proteína ou carboidrato e 9 kcal por grama de gordura. Metas próprias podem ser informadas no perfil. A variação de peso usa duas janelas de sete dias. O ajuste de metas é manual. [Mifflin et al.](https://pubmed.ncbi.nlm.nih.gov/2305711/) · [Morton et al.](https://pubmed.ncbi.nlm.nih.gov/28698222/)

Os modelos são Codable e o estado é salvo em transações pelo Core Data sobre SQLite. A versão do backup é verificada antes da restauração. O armazenamento usa a proteção de arquivos do iOS. O JSON inclui fotos e perfil, enquanto o CSV contém as entradas do diário. A consulta online, se habilitada, envia o código do produto ao Open Food Facts.

## Gerar e instalar o IPA

1. No GitHub, abra **Actions → Kal IA · Build iOS → Run workflow** no repositório que contém o projeto. Comece com **widgets** desmarcado para usar a configuração principal de assinatura pessoal.
2. Após a execução, abra o artefato **KalIA** e extraia **KalIA.ipa**. O job testa no simulador, compila para iPhone arm64, valida as propriedades do app e verifica o pacote.
3. Conecte o iPhone e confirme a confiança no computador, quando solicitada. No Sideloadly, selecione o iPhone, abra o IPA e use sua conta Apple para assinar e instalar. No AltStore Classic, use o AltServer para configurar o aparelho e abra o IPA com o AltStore. Siga os pré-requisitos da ferramenta para Windows. [Sideloadly](https://sideloadly.io/) · [AltStore Classic](https://faq.altstore.io/altstore-classic)
4. Se o iOS exigir, habilite **Ajustes → Privacidade e Segurança → Modo de Desenvolvedor** e confirme após reiniciar. Siga as instruções da ferramenta para renovar a assinatura pessoal. Para contas gratuitas, o Sideloadly documenta validade de sete dias. Mantenha a mesma conta e o identificador efetivo do aplicativo nas atualizações. Exporte um backup antes de reinstalar ou mudar a assinatura. [Modo de Desenvolvedor Apple](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device) · [Validade da assinatura pessoal](https://sideloadly.io/#faq)

O IPA do workflow sai sem assinatura e passa pela assinatura pessoal antes da instalação. Mantenha credenciais e backups fora do repositório.

### Abrir no Xcode

Em macOS, instale Xcode e [XcodeGen](https://github.com/yonaskolb/XcodeGen), rode o comando abaixo e abra **KalIA.xcodeproj**.

~~~sh
xcodegen generate --spec project.yml
~~~

O esquema **KalIA** inclui os testes **KalIATests**. Para o projeto opcional com widgets, gere com **project-widgets.yml**. Configure o App Group **group.com.kal.ia** para o aplicativo e a extensão com perfis de assinatura compatíveis. O workflow também aceita essa variante como compilação sem assinatura. Os widgets recebem um resumo local de energia, macros e próxima refeição. Habilitar o bloqueio desativa esse compartilhamento.

### Verificação

A suíte cobre TMB, TDEE, metas, porções, totais e dados ausentes, busca offline, planejamento, troca de datas, CSV, backup, persistência SQLite, leitura de rótulo, código de barras, horário silencioso e falhas de rede. O relatório de testes é publicado pelo workflow quando disponível. Câmera, permissões, Face ID, notificações, acessibilidade e desempenho precisam ser validados em um iPhone real.

## Catálogo e atribuições

- **TACO**. Catálogo local com os 591 alimentos que têm energia numérica na 4ª edição. Os dados se referem a 100 g de parte comestível. Valores ausentes ou informados como traço aparecem como indisponíveis. Medidas caseiras usam uma equivalência cadastrada para cada alimento. [NEPA/UNICAMP, TACO, 4ª ed., 2011](https://nepa.unicamp.br/tabela-brasileira-de-composicao-de-alimentos-4a-edicao/)
- **Open Food Facts**. Consulta opcional com identificação da aplicação, cache separado dos alimentos pessoais e da TACO, e limite de 12 consultas em 60 segundos. O aplicativo mantém a atribuição nos produtos baixados e permite revisão local. Dados sob ODbL. [Documentação da API](https://openfoodfacts.github.io/documentation/docs/Product-Opener/api/) · [Licença ODbL](https://opendatacommons.org/licenses/odbl/1-0/)
- **TBCA e USDA**. A TBCA é referência de consulta sem redistribuição da base neste projeto. O USDA disponibiliza dados sob CC0, sem inclusão nesta versão. [TBCA](https://www.tbca.net.br/) · [Licença USDA FoodData Central](https://fdc.nal.usda.gov/api-guide/#licensing)

Para reconstruir a TACO a partir do PDF oficial, use Python com **pdfplumber** e rode **python Scripts/import-taco.py arquivo-taco.pdf KalIA/Resources/FoodDatabase/taco.json**.

As referências de produto orientaram fluxos de foto, diário, busca e acompanhamento de nutrientes. A marca usa o monograma **K** nos ícones do app e do widget. A foto editorial gerada com ImageGen está em **KalIA/Resources/Assets.xcassets/BrazilianMeal.imageset**. Os ícones podem ser recriados com **Scripts/make-brand.py** e Pillow. [Calograph](https://play.google.com/store/apps/details?id=com.calograph.app) · [Cal AI](https://www.calai.app/) · [MyFitnessPal](https://support.myfitnesspal.com/hc/en-us/articles/360032624771-How-to-use-the-Barcode-Scanner) · [YAZIO](https://www.yazio.com/) · [FatSecret](https://www.fatsecret.com/br) · [Cronometer](https://cronometer.com/)

Brief da fotografia no ImageGen integrado: prato feito caseiro com arroz branco, feijão carioca, peito de frango grelhado, couve e tomate em prato de cerâmica escura. Composição editorial fotorrealista 3:2, ângulo oblíquo superior, luz natural direcional, fundo de linho escuro e nenhuma marca ou texto.

## Limites desta entrega

- A foto da refeição é analisada no dispositivo pelo Vision. O detector FoodSeg103 roda com Core ML. As caixas detectadas modulam porções de referência de 31 classes vinculadas à TACO. Ingredientes ocultos ou fora do catálogo exigem revisão. Conversão reproduzível em Scripts/convert-food-detector.py. Pesos originais e atribuição: https://huggingface.co/magnusdtd/yolov8-foodseg103 (os metadados do arquivo ONNX indicam AGPL-3.0). O OCR Vision lê rótulos e exige a escolha da coluna, da base e a revisão dos valores. A área visível não determina peso ou ingredientes ocultos. O total considera apenas os itens reconhecidos e aceitos.
- O planejador usa regras locais e uma biblioteca inicial de dez receitas. Ele informa desvios das metas, considera os preços locais cadastrados e compara o custo estimado com o orçamento do período. Restrições digitadas são confrontadas com os ingredientes conhecidos.
- O Bzn Coach responde por regras a partir do diário e do catálogo. Para futuras integrações com Bzn Water e HealthKit, o domínio define o contrato de leitura autorizada **WellnessImportSource**. Os conectores ainda precisam ser implementados.
- O armazenamento usa um estado de domínio versionado em Core Data. Mudanças futuras de formato exigirão a migração correspondente.
- A compilação com SDK iOS, os testes XCTest e a geração do IPA são executados pelo runner macOS do GitHub Actions.

### Estimativa pelo prato inteiro (1.4)

O Kal IA processa a foto localmente. O detector verifica sinais de comida e identifica itens visíveis. O modelo NutriConsistNet V2, de arunapb, estima o peso, a energia e os macronutrientes do prato completo. A lista de alimentos identificados é descritiva. A estimativa total entra uma única vez no diário. Fibras ficam indisponíveis nessa análise.

Adaptação dos pesos para Core ML por Kal IA, com normalização RGB e pesos de meia precisão. [NutriConsistNet V2, revisão 2a3d367](https://huggingface.co/arunapb/nutriconsistnet/tree/2a3d367ebc22df93d077c3833a7c92bdf16d6614) · [licença CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

As 64 fotos em Tests/PlateFixtures são cópias JPEG de exemplos da divisão oficial de teste do [Nutrition5k, Thames et al.](https://github.com/google-research-datasets/Nutrition5k), obtidas do [espelho RGB](https://huggingface.co/datasets/ai5labsOfficial/nutrition5k) sob [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). O CSV registra os valores de referência e as estimativas locais da versão 1.3 para a comparação pareada. Zero na coluna de comparação indica abstenção.

### Reconhecimento regional (1.5)

Após identificar comida, o app classifica quatro regiões com o modelo de aitalo para alimentos brasileiros. A presença conjunta de arroz e feijão permite complementar os nomes visíveis e moderar o peso total usando porções de referência. Os macronutrientes acompanham o peso ajustado. A estimativa continua local e automática.

Pesos sob Apache-2.0, adaptados para Core ML e meia precisão com Scripts/convert-brazilian-food.py. [Modelo e dados de treinamento](https://huggingface.co/aitalo/convnext-tiny-comida-brasileira/tree/4dd99182f15ce2969ed369cd42fa877426829847). O teste opcional brazilian_test compara as duas estratégias nas mesmas fotos de refeições escolares. As referências de energia usam preparações representativas da TACO. A massa é a da refeição no prato e exclui a sobremesa.
