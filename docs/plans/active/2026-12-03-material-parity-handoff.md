# Materiali di Hearth Below sul portatile

Il [piano attivo di parità dei materiali](2026-12-03-material-parity.md) contiene lo stato verificato, le referenze e i criteri. Riprendi il checkout di lavoro `godot_rpg_game` dalla root Git che contiene `game/`, `docs/`, `codex/` e `source_assets/`. Questo handoff include modifiche locali al checkout. Porta con te quello stato, compresi i file nuovi, oppure sincronizza il change set prima di aprire il progetto sul portatile.

## Prima generazione sul portatile

1. Segui il [setup portatile](../../project/portable-setup.md) e apri la root Git come progetto attendibile in Codex. L'entry di progetto carica le skill e i profili specializzati. [Setup Codex](../../../codex/README.md)
2. Usa Blender 4.2 con **AI Pipeline Workflow**, accesso Codex con il login ChatGPT e **Project Folder** puntato a questa root. Un benchmark usa una scena Blender separata. Il file di produzione va modificato nella sessione visibile quando la richiesta riguarda un asset reale. [Blender setup](../../../dependencies/blender/README.md) · [Nodo Generate Image](../../../dependencies/blender/ai_pipeline_workflow/README.md)
3. Recupera la libreria **PNG Skyrim locale** dalla tua installazione o dalla tua copia privata seguendo la [guida alle referenze](../../art/skyrim-reference-library.md#restore-the-texture-library). Usa il percorso installato sul portatile. Gli archivi BSA possono restare nella directory `Data` di Skyrim.
4. Se trasferisci anche `hearth-below-material-parity-handoff.zip`, estrailo accanto al checkout o in uno scratch del portatile. Contiene le tavole, i PNG originali del legno e i report con prompt e hash. `evidence-index.json` collega i nomi portatili agli originali. I percorsi del vecchio PC nei report attestano la provenienza delle prove. Per le nuove chiamate risolvi i file locali e ricrea o ricollega i crop con il catalogo Skyrim.

## Casi pronti da riprendere

Nello ZIP, `next-cases/prepare.py` ricostruisce i percorsi per la macchina corrente. Il pacchetto contiene dieci contesti ossei, cinque correzioni di terracotta, dieci prove esplorative su terreno e il caso del sedimento R4 per la riproduzione del preflight. Le tre famiglie di terreno della serie esplorativa mantengono le proprie verifiche di trasferimento.

Con Python e i pacchetti `Pillow==11.0.0` e `lz4`, lancia dalla root Git trasferita:

```powershell
python "<ZIP estratto>/next-cases/prepare.py" --project-root . --data-dir "<Skyrim Special Edition/Data>" --output "<cartella nuova>"
python tools/art/run_material_style_probe.py --cases "<cartella nuova>/bone.json" --output "<cartella preflight nuova>" --dry-run
```

Puoi ripetere `--lane` nella preparazione per selezionare `bone`, `terracotta`, `terrain` o `sediment-witness`. Il programma ricostruisce le diffuse e i crop dai tuoi BSA locali. Le guide originali, i risultati precedenti e le tavole native già renderizzate restano riscontri privati. Il test di migrazione ha verificato **45 PNG identici byte per byte** e l'ordine degli input di tutti e quattro i manifest con Blender 4.2.1 e nodo 0.3.3. Il report `next-cases/preflight-verification.json` conserva la distinzione tra preflight e generazione reale.

Il file di checkout [prove esplorative terreno](../../art/references/material-benchmark-screening-terrain.json) funziona anche con la libreria PNG locale ripristinata.

## Legno al passaggio

Il nodo ha restituito **dieci soggetti distinti**: ciotola, porta, balustro, lira, sgabello, mestolo, cofanetto, passerella, gronda a scandole e tavoletta. I confronti includono il risultato al 100%, la vista ridotta a 256 px e gli input nativi. Tutti e dieci ora superano la revisione interna del materiale. Sul cofanetto la R2 ha ripreso fibra più calma sulle assi inferiori e ombre locali sotto coperchio e bande. Il nuovo riferimento è un ritaglio da `Skyrim - Textures3.bsa`, `textures/clutter/furniturehighchest01.dds`, coordinate `(77, 264, 144, 333)`. Nel pacchetto trovi anche il confronto con la R1 e la guida di forma originale.

Lira, sgabello, mestolo, cofanetto R2 e tavoletta hanno trasparenza nel PNG originale. Gli altri cinque PNG sono opachi con tracce fino a valore RGB 1 sul bordo. Per la gronda, la finitura del legno è utile anche se la vista mostra un piccolo fianco. La porta iniziale è stata generata con il nodo 0.3.1. Le prove più recenti usano 0.3.3. Tieni la valutazione del materiale, della vista e del file consegnabile come verifiche distinte. La tavola è pronta per il riscontro dell'autore.

## Cosa resta

| Famiglia | Stato osservato | Prossima prova |
| --- | --- | --- |
| Legno | Dieci su dieci passano il controllo del materiale dopo la correzione del cofanetto. | Sottoponi la tavola all'autore. Qualifica vista e PNG per gli asset che andranno a Tripo. |
| Pelle | Pelle glabra nella direzione approvata. Tre trasferimenti di pelle secca sotto carico verificati. La peluria rada a 1:1 ha perso la direzione o è diventata una fascia continua. | Completa le prove su anatomie e condizioni distinte. Per la peluria integra gruppi corti e direzionali, con pelle leggibile tra loro. Tieni separate cicatrici, ferite, pelo e altre caratteristiche richieste. |
| Osso e chitina | Il segugio scheletrico R2 passa come calibrazione visiva di osso con crop nativi. La chitina ha perso le macchie minerali, con bande e microsegni ancora visibili sulle piastre. | Avvia dieci contesti ossei distinti dopo la calibrazione. Rivedi la chitina con accenti organici corti, irregolari e localizzati. Verifica corno, scaglie e pelo con proprie referenze. |
| Metalli | Rame tornito e argento hanno campioni dal nodo. Anche ferro ossidato e bronzo hanno campioni iniziali. Le prove plate restano nella corsia già sospesa dall'autore. | Prova il peltro tondo, poi trasferisci le singole finiture su soggetti diversi. Controlla curvatura, variazione cromatica, contatti e dimensione degli highlight con referenze metalliche specifiche. |
| Terracotta e altri prop | Un campione di tegola ora ha una sezione ortografica leggibile. La seconda ripetizione ha recuperato l'opacità. Cinque correzioni del lotto restano pronte al preflight. | Completa l'argilla opaca, poi riprendi ceramica smaltata, vetro, gemme e pergamena dai casi esistenti. |
| Pietra, terreno e ambiente | Cinderhold è una verifica in scena di quattro materiali. Basalto e alcune altre superfici hanno campioni iniziali. Nel sedimento R4 le giunte si raccordano, ma ricompaiono catene di macchie scure nel 3 × 3. | Usa una distribuzione originale più irregolare delle tasche, conservando il granulo inglobato e i toni R4. Continua con tipi distinti di pietra, terreni, neve, ghiaccio, legno esterno e vegetazione. |
| Cuoio e tessuti per equipaggiamento | Il lotto cuoio da dieci è pronto per il riesame dell'autore. I campioni di stoffa scura hanno una prima verifica. | Riprendi i casi cuoio che hanno grana troppo uniforme, poi qualifica altri tessuti e finiture su soggetti diversi. |

La [matrice del piano](2026-12-03-material-parity.md#latest-node-comparisons) e i suoi manifest mantengono anche i campioni meno avanzati, tra cui sabbia e ghiaia, fango, fondobosco, cenere, intonaco a calce, ardesia e ghiaccio non glaciale. La torcia è in carico a un'altra chat.

## Come riprendere senza lo storico della chat

- Leggi [AGENTS.md](../../../AGENTS.md), la [skill texture](../../../codex/plugins/godot-rpg-game/skills/godot-rpg-game-textures/SKILL.md) e il [brief](../../art/material-generation-brief.md). Usa il piano e i report per distinguere una prova eseguita da una pianificata.
- Usa Skyrim come riferimento primario. Dai all'immagine di forma un ruolo separato dalle diffuse di finitura. Se ti manca il tipo di superficie, ricostruiscilo dal catalogo o registra perché serve una fonte esterna.
- Esegui `python tools/art/run_material_style_probe.py --cases <manifest.json> --output <cartella-nuova> --dry-run` dalla root Git. Poi usa lo stesso harness con `--save-blend` e una cartella diversa per il nodo reale. Conserva PNG, prompt realmente inviato, ordine e hash degli input.
- Verifica la lettura del materiale al 100% e a scala di gioco. Per i tile controlla i bordi opposti e il 3 × 3, anche quando il controllo numerico delle giunte passa. Per un master 3D con fondo predefinito usa `python tools/art/check_concept_frame.py --opaque-black <png>` e guarda silhouette e camera. Due prove con il parametro del tool forzato hanno chiuso la chiamata senza PNG. Con il trasporto normale lo sgabello è stato generato di nuovo e ha conservato l'alfa.
- Usa i sei subagenti per famiglie diverse e fai la revisione finale come supervisore. Un campione ben riuscito apre la verifica con almeno dieci soggetti distinti per famiglia. Mostra la tavola e gli originali all'autore e riapri le prove respinte. Aggiorna il piano e le istruzioni solo con risultati verificati.

## Messaggio da dare alla chat del portatile

```text
Sto continuando il progetto godot_rpg_game dal portatile. Apri la root Git del checkout trasferito e leggi AGENTS.md e docs/plans/active/2026-12-03-material-parity-handoff.md. Riprendi il piano di parità dei materiali già iniziato. Trovi i confronti del legno e i PNG originali nello ZIP di handoff, se presente.

Imposta un Codex Goal per ottenere, su asset originali, risultati del nodo Generate Image di Blender visivamente molto vicini alle referenze Skyrim del progetto per tutte le famiglie attive. Usa i sei subagenti su materiali distinti e supervisiona personalmente le prove. Parti dalle verifiche aperte nel file di handoff. Usa referenze Skyrim locali, confronti al 100% e a scala di gioco, e un 3 × 3 per i tile. Dopo un campione convincente verifica almeno dieci soggetti diversi della stessa famiglia e mostrami la tavola prima di considerarla approvata. Aggiorna piano e skill con i risultati reali. La torcia resta assegnata all'altra chat.
```
