# Correção de impressão para a PertoPrinter ITC-01 (Windows)

Sua PertoPrinter imprime **imagens e QR Code com listras brancas**, **para no meio** ou **não corta o papel**? Este projeto corrige isso no Windows, com um clique, sem trocar peça nem firmware.

> Projeto independente da comunidade. Não é um produto da Perto S.A. nem tem ligação com a empresa.

| Antes (driver oficial) | Depois (com a correção) |
|---|---|
| ![Texto e bloco preto cheios de listras brancas](fotos/antes-driver-oficial.jpg) | ![Texto, linhas e bloco preto impressos por inteiro](fotos/depois-corrigido.jpg) |

## Serve para a minha impressora?

Foi feito e testado em uma PertoPrinter ITC-01 de 80 mm, ligada por USB. Compare com a sua:

- **Firmware:** `F94JX001`. Aparece no autoteste, na linha "Versao FW".
- **USB:** `VID_1ABD&PID_0010`. Fica no Gerenciador de Dispositivos, em Detalhes > IDs de Hardware.
- **Sintoma:** textos do autoteste saem perfeitos, mas o que vem do computador sai listrado.

<img src="fotos/autoteste.jpg" alt="Autoteste da impressora com a versão do firmware F94JX001" width="320">

Outras versões podem funcionar, mas não foram testadas. Se testar, conte o resultado em uma [issue](https://github.com/deeviiN/driver-perto-itc01/issues).

**Se até o autoteste sai com falhas**, o problema costuma ser a cabeça térmica suja ou gasta, e esta correção não resolve. Desligue a impressora, espere esfriar e limpe a cabeça com álcool isopropílico.

## Requisitos

- Windows 10 ou 11 de 64 bits (testado no Windows 11 Pro, versão 10.0.26100)
- Conta com permissão de administrador
- Internet na primeira instalação, se o driver oficial ainda não estiver no computador

## Instalação

1. Clique em **Code > Download ZIP** e **extraia a pasta inteira**.
2. Ligue a impressora e conecte o cabo USB.
3. Dê dois cliques em **`INSTALAR.bat`** e clique em **Sim** na janela de administrador.
4. No final, responda **S** para imprimir uma nota de teste.
5. Nos seus programas, escolha a impressora **Perto ITC-01**.

O Windows pode avisar que o arquivo é desconhecido, porque o `.bat` não tem assinatura digital. O código está todo aqui para você conferir. Para continuar, clique em **Mais informações > Executar assim mesmo**.

### O que o instalador faz

1. Se faltar o driver oficial da Perto (versão 2.5), baixa e instala.
2. Compila o `PertoPonte.cs` com o compilador que já vem no Windows e o instala como serviço.
3. Cria a impressora **Perto ITC-01** e a fila interna que o serviço usa.

O driver oficial não faz parte deste repositório, porque pertence à Perto S.A. Ele é baixado de `suporte.pediraqui.com`, um site de terceiros, e só é executado se o SHA-256 for exatamente este:

```
96D7EE4E926DC7D108327B0226F3DDC711265E1366F91D5B554C670A0CC3526A
```

O driver oficial é assinado com um certificado da própria Perto, que o instalador dela adiciona aos certificados confiáveis do Windows.

**Sem internet, ou se o download falhar:** coloque o arquivo `setup-ptptrtec_2.5.exe` em uma pasta chamada `driver-oficial`, ao lado do `INSTALAR.bat`, e rode de novo.

## Como funciona

![Teste enviado direto para a impressora: os blocos que deveriam ser pretos saem listrados](fotos/antes-listras.jpg)

O teste acima foi enviado **sem driver nenhum**, e as listras continuaram. O driver oficial manda a imagem certa; quem a estraga é o firmware da impressora. Por isso, reinstalar o driver não adianta.

```
Seu programa
   -> impressora "Perto ITC-01" (driver oficial)
   -> porta local 127.0.0.1:9131
   -> serviço PertoPonte (corrige os comandos)
   -> fila "Perto ITC-01 USB (interna)"
   -> impressora
```

| Defeito observado | Correção |
|---|---|
| `GS v 0` (imagem) desloca metade dos bytes e deixa listras | Converte para `ESC * 33`, em faixas de 24 pontos |
| `ESC @` parece apagar o que ainda não foi impresso, inclusive o corte | Remove o comando e restaura só o necessário |
| A impressora travou depois de barras pretas na largura toda | Clareia áreas com mais de 400 dos 576 pontos acesos por 4 linhas ou mais |
| `ESC J n` avança metade do esperado | O avanço é feito com faixas em branco |

Em uma nota de teste com QR Code, a imagem convertida ficou idêntica, ponto a ponto, à gerada pelo driver oficial.

O serviço roda com a conta limitada `LocalService`, só aceita conexões do próprio computador e não envia nada para a internet.

## Problemas comuns

| Problema | O que fazer |
|---|---|
| "Impressora nao encontrada no USB" | Ligue a impressora, confira o cabo e rode o `INSTALAR.bat` de novo |
| Ainda sai com listras | Confira se escolheu **Perto ITC-01**, e não a fila **USB (interna)** |
| Não imprime nada | Desligue a impressora por 10 segundos e ligue. Veja se o serviço **Perto ITC-01 - corretor de impressao** está em execução |
| Travou no meio | Cancele a impressão, reinicie a impressora e tente de novo |
| Quero abrir a gaveta de dinheiro | Em `PertoPonte.cs`, mude `Gaveta = false` para `true` e rode o `INSTALAR.bat`. Não foi testado |

Os registros ficam em `C:\ProgramData\PertoITC01\ponte.log`, sem o conteúdo das impressões. O resultado da instalação fica em `instalar.log`, na pasta do projeto.

Ao abrir uma issue, informe a versão do Windows, o firmware do autoteste, esses dois registros e uma foto da impressão. **Cubra dados pessoais e fiscais antes de enviar fotos de notas.**

## Desinstalação

Dê dois cliques em **`DESINSTALAR.bat`**. Ele remove o serviço, a porta e a fila interna. A impressora volta a usar só o driver oficial, que continua instalado.

## Arquivos

| Arquivo | Função |
|---|---|
| `INSTALAR.bat`, `instalar.ps1` | Instalação |
| `DESINSTALAR.bat`, `desinstalar.ps1` | Remoção |
| `PertoPonte.cs` | Código do serviço que corrige a impressão |
| `testar.ps1` | Imprime uma nota de exemplo com QR Code |

## O que ainda não foi testado

- Instalação em um computador que nunca teve o driver oficial
- `DESINSTALAR.bat`
- Windows 10, outros firmwares, papel de 58 mm, porta serial, autenticador e gaveta

Relatos e correções são bem-vindos por issue ou pull request.

## Licença

Código sob a [licença MIT](LICENSE): pode usar, modificar e distribuir, sem garantia. "Perto" e "PertoPrinter" são marcas de seus donos, citadas apenas para identificar a impressora.
