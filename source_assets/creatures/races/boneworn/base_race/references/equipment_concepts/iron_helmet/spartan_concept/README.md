# Boneworn Spartan iron helmet

The [front](front.png) is the owner-approved concept. The owner selected the exact PNG on 2026-12-03. It follows the Boneworn cranium, has a long central nasal, and uses the semi-painted iron finish now described in the [equipment texture style guide](../../../../../../../../../docs/art/equipment-texture-style.md). The darker contact shadows and wear are part of the pictured material. This is a concept, with physical fit to be verified on a 3D mesh.

| View | Selection | SHA-256 |
| --- | --- | --- |
| [Front](front.png) | Accepted directly by the owner. Its bytes match their supplied image. | `f216f62f739caf0de22ed63678e83870405e222f08e76c4160c9c4a78c877479` |
| [Left](left.png) | Selected profile. Five reviewers confirmed the match to the front for concept use under the former review workflow. | `b3d5f1d5fb6e43f7fb0b9ebf20dbf52b274d62653d5657aa2e066f64beda528f` |
| [Back](back.png) | Selected rear concept. It preserves the cheek spacing and shows the nasal through the opening. The nasal tip is around 40 px lower in this image than in the front. Align the nasal to the front and profile during modeling. | `05a05297f5ab00d98af3b0d107d418a63406d665b7c2fbfbe68e94fcc6aa0391` |

## Weathered iron front variant

[Weathered iron front](front_weathered_iron.png) is a concept variant for review. It restores broad painted contrast with dark temples, warm oxidation and intermittent pale wear. Sparse pitting and isolated scratches replace the repeated cellular motif. The main front and associated views are the approved set.

Keep shape and material in separate image inputs. Direct contrast edits on the textured front amplified its cellular pattern. First remove surface information from the approved front to make a neutral shape plate. Then use that plate and a separate weathered iron diffuse crop to rebuild the finish. Both ImageGen calls used an opaque background. The framing check detected one dominant subject in the delivered front.

| File | Role | SHA-256 |
| --- | --- | --- |
| [Approved front](front.png) | Sole input for the neutral shape pass. | `f216f62f739caf0de22ed63678e83870405e222f08e76c4160c9c4a78c877479` |
| [Neutral shape](source_inputs/front_neutral_shape.png) | First input to the material pass, defining the front view, silhouette and rivet placement. | `d4a213fcb74d7c81922e738ef27e84e6d2b15bbb8b2a8e671a4df0c1de42c1f6` |
| [Skyrim iron plate diffuse crop](../../../../../../../../../texture_style_references/skyrim/png/studies/equipment/iron_plate_detail.png) | Second input to the material pass, for color, painted values and wear distribution. The file is in the local reference library. | `5710b60224391b5873c0b78051e4306fb6aa8a04ea3f6a1f5de2bd584f312839` |
| [Weathered iron front](front_weathered_iron.png) | Output of the material pass. | `a8e41f21db1e75e918bd4430eaa153d2b3f57ebc3bc5a5464ffb4ef0969e0bf6` |

### Neutral shape prompt

```text
Converti questo stesso elmo in uno studio di forma in argilla grigia opaca, pulita e uniforme. Conserva con precisione silhouette, proporzioni, luce e ombre della forma, frontale ortografico, grandi aperture, nasale e i quattro rivetti. Sfondo invariato. Rimuovi completamente ruggine, cromie, graffi, abrasioni e qualsiasi trama o poro. Sulla calotta e sui guanciali deve restare solo l’ombreggiatura liscia della forma, come un modello non texturizzato. Una sola immagine dello stesso elmo.
```

### Weathered iron prompt

```text
Dipingi questo esatto elmo dell’immagine 1 come un asset di Skyrim del 2011. L’immagine 1 fissa tutti i contorni e le forme, la posizione dei quattro rivetti e il singolo frontale ortografico. L’immagine 2 fissa soltanto il carattere della diffuse di ferro invecchiato: ferro antracite blu-grigio, chiazze opache di ossido bruno spezzate e irregolari, usura chiara intermittente sui bordi, ombre profonde da diffuse dipinta. Dai volume alla calotta con variazioni larghe di colore e con le tempie più scure. Le zone esposte della calotta mostrano lamiera continua, piccole scalfitture isolate e puntinature sparse solo in alcune chiazze. Le ombre restano leggibili sotto il sopracciglio e attorno ai rivetti a filo. Niente reticolo, celle, riccioli o nuove scanalature. Conserva lo sfondo grigio, la silhouette e la costruzione dell’immagine 1.
```

## Weathered iron rear and left profile

The weathered iron concept set has three single-view PNGs. Use the [front](front_weathered_iron.png) for the material direction and the other views for the rear and left forms shown in the supplied concepts. All images are 1254 × 1254. The views approximate an orthographic reference set. The exact underlying shape and camera alignment require the authored 3D source.

Run a neutral shape pass for each view before repainting the diffuse appearance. A direct transfer from the finished front reproduced its scratch placement and fine curls on the back. The two retained material passes use the view-specific neutral shape and the same iron diffuse crop as the front. The final left edit restores the narrow highlight from the brow onto the temple ridge, tapering into the crown. The rear remains free of a painted highlight floating above its rim. The reported highlight crop identifies the location visually. The original left file supplied the same highlight as an ImageGen input.

| File | Role | SHA-256 |
| --- | --- | --- |
| [Rear](back_weathered_iron.png) | Straight rear based on the supplied view with the short visible nasal. The physical hem has intermittent wear. | `97734f81b59b1407445060dce49dcda1187e566b4390bdce15c5d31e435aa59d` |
| [Left profile](left_weathered_iron.png) | Left profile with the original brow-to-temple highlight restored and the neighboring metal free of the recurring diamond pattern. | `40978e4593401f2749e82b1a1ff78e4a45521e78ff8cc74e81bd5033977e70ee` |
| [Rear neutral shape](source_inputs/back_neutral_shape.png) | First input for the rear material pass. | `c47b62305aa0da9a00f41646df5a2f703f081daa0e209392f0842d0c038442b3` |
| [Left neutral shape](source_inputs/left_neutral_shape.png) | First input for the left material pass and third input for the highlight pass. | `ae3b0bbcd9cd49770c575034f0597bc18b0a0a38d34836fba6a6921497ff8ccf` |
| [Left before highlight](source_inputs/left_weathered_before_highlight.png) | First input for the localized highlight pass. | `6c31aa90079326bf77fbb0863a79bbb29226a0c6e455d6bb080f9e83aa5dc355` |

All passes used built-in ImageGen with transparent background off. The frame check found one dominant subject in each delivered view. The crown, eye opening, nasal tip, cheek guards, painted fasteners and the location of the highlight were also checked visually.

### Rear neutral shape

Ordered inputs are [supplied short-nasal rear](source_inputs/back_short_nasal.png), [front neutral shape](source_inputs/front_neutral_shape.png).

```text
Trasforma la prima immagine di questo elmo in uno studio di forma in argilla grigia opaca completamente liscia. Mantieni esattamente il retro ortografico centrato, silhouette, altezza, calotta stretta, profilo reale dell’orlo, punte dei guanciali e il piccolo tratto di nasale già visibile al centro sotto l’orlo. Usa la seconda immagine solo come esempio di argilla liscia, mantenendo la vista della prima. Conserva le ombre che fanno leggere la forma, lo sfondo grigio e i margini. Elimina tutto il reticolo, i graffi, l’ossido e i riflessi dipinti, compresa la riga chiara separata dalla geometria. Un solo elmo visto da dietro.
```

### Left neutral shape

Ordered inputs are [original left](left.png), [front neutral shape](source_inputs/front_neutral_shape.png).

```text
Trasforma la prima immagine di questo elmo in uno studio di forma in argilla grigia opaca completamente liscia. Mantieni esattamente sagoma e inquadratura del profilo sinistro, nasale a sinistra, un’apertura visibile, due rivetti sul guanciale, punta lunga e profondità della calotta. Usa la seconda immagine solo come esempio di argilla liscia, mantenendo la vista della prima. Conserva le ombre che fanno leggere la forma, lo sfondo grigio e i margini. Rimuovi completamente ruggine, cromie, reticolo, graffi e microtrama. Un solo elmo in una singola immagine di profilo.
```

### Rear iron

Ordered inputs are [rear neutral shape](source_inputs/back_neutral_shape.png), [Skyrim iron plate diffuse crop](../../../../../../../../../texture_style_references/skyrim/png/studies/equipment/iron_plate_detail.png).

```text
Dipingi in ferro forgiato la sagoma già pronta dell’immagine 1, conservando esattamente il singolo retro ortografico dell’elmo, orlo, guanciali, punta del nasale e fondo grigio. Il ritaglio 2 serve per il carattere della diffuse Skyrim del 2011: ferro opaco blu-grigio scuro, ombre profonde e riflessi dipinti poco saturi. Conserva la levigatezza dell’argilla sulla calotta. Crea volume con ampie variazioni di valore e macchie brune morbide, irregolari, interrotte, grandi circa un decimo della larghezza dell’elmo. Solo sporadica abrasione superficiale sulla vera piega inferiore e nessuna linea chiara parallela sopra di essa. I due guanciali sono leggibili ma in ombra. Lamiera continua senza rilievi fitti, reticolo, riccioli, cordonature, incisioni o decorazioni. Non aggiungere graffi lunghi.
```

### Left iron

Ordered inputs are [left neutral shape](source_inputs/left_neutral_shape.png), [Skyrim iron plate diffuse crop](../../../../../../../../../texture_style_references/skyrim/png/studies/equipment/iron_plate_detail.png).

```text
Dipingi in ferro forgiato la sagoma già pronta dell’immagine 1, mantenendo esattamente il singolo profilo sinistro dell’elmo, apertura, nasale a sinistra, due rivetti e fondo grigio. Il ritaglio 2 serve per il carattere della diffuse Skyrim del 2011: ferro opaco blu-grigio scuro, ombre di contatto profonde e usura dipinta chiara ma intermittente sul sopracciglio e sul guanciale. Conserva la levigatezza dell’argilla sulla calotta. Crea volume con ampie variazioni di valore e macchie brune morbide, irregolari, interrotte, grandi circa un decimo della larghezza dell’elmo. Lamiera continua senza rilievi fitti, reticolo, riccioli, cordonature, incisioni o decorazioni. Piccole abrasioni separate tengono vivi i bordi esistenti.
```

### Left temple highlight

Ordered inputs are [left before highlight](source_inputs/left_weathered_before_highlight.png), [original left](left.png), [left neutral shape](source_inputs/left_neutral_shape.png).

```text
Ritocco localizzato dell’immagine 1, il laterale dell’elmo in ferro semi-painted. Mantieni inquadratura, silhouette, rivetti, ossido e finitura esistenti. Nel laterale originale 2 osserva solo il riflesso argentato che dal vertice del sopracciglio sale in diagonale lungo lo spigolo della tempia e si fonde nella calotta. Ripristina nello stesso punto della prima immagine quel riflesso stretto, con il picco al raccordo e una sfumatura irregolare verso l’alto. Fallo proseguire per poco sul bordo dell’occhio e sul sopracciglio esistenti. L’immagine 3 mostra in argilla dove corre lo spigolo. Riprendi dal laterale originale 2 solo posizione, contrasto e forma del riflesso, non il motivo superficiale. Lascia la lamiera circostante esattamente come nell’immagine 1, con superfici continue e senza reticolo a rombi o a riccioli. Un unico PNG laterale sullo stesso grigio.
```

## Reproduce the setup

All selected views are original 1254 × 1254 PNGs from the built-in ImageGen tool with transparent background off. Reruns can vary. Use the preserved files to recover this exact checkpoint. A flat atlas was outside the scope of the final concept.

| Generation | Ordered image inputs |
| --- | --- |
| Front | [Skull front](../../../equipment_fit/head/front.png), [skull left](../../../equipment_fit/head/left.png), [discarded layered helmet used for its iron finish](layered_iron_material_reference.png), `texture_style_references/skyrim/png/studies/equipment/iron_rivet_detail.png` from the [local reference collection](../../../../../../../../../docs/art/references/skyrim-equipment-index.md) |
| Left | [Approved front](front.png), [skull left](../../../equipment_fit/head/left.png) |
| First rear | [Approved front](front.png), [left](left.png), [skull back](../../../equipment_fit/head/back.png) |
| First nasal correction | [First rear](source_inputs/back_initial.png), [approved front](front.png), [left](left.png) |
| Selected rear | [Rear with short nasal](source_inputs/back_short_nasal.png), [approved front](front.png) |

| Additional input | SHA-256 |
| --- | --- |
| [Skull front](../../../equipment_fit/head/front.png) | `863131070026f0b4f54e063ae499522b39d2da17e67d5905c9ef6874b4a025c4` |
| [Skull left](../../../equipment_fit/head/left.png) | `0f7b6897b18d6228ea11746669cb0f2d63b63b5385291c2011f752786afc71af` |
| [Skull back](../../../equipment_fit/head/back.png) | `16dee66d49c0879714ba4be6547ed312ab288372c45daccee2e1f0700e2ca5e4` |
| [Layered iron finish reference](layered_iron_material_reference.png) | `5c683798370670b11559de5d13c4299608ca4c69dd31041d737d9197ba63df5e` |
| `texture_style_references/skyrim/png/studies/equipment/iron_rivet_detail.png` | `45a6e80fda37d3cb47d8e92233b6800e0633624f0ead1abb2aa605784a8dbf82` |
| [First rear](source_inputs/back_initial.png) | `cf0a0496a90d18bacd71847ed944fa8b723fa7e4c81cf64dba23bc0248e7cc58` |
| [Rear with short nasal](source_inputs/back_short_nasal.png) | `88595fb6a5ccb0caf80eab993684c42bd3b4ecd9624734ffd4daeca149a55906` |

The first shell was too broad for the skull. The accepted front used the native head images for its proportions and carried over just the previous iron treatment. The first rear omitted the nasal under the nape rim. Successive rear edits restored it and brought the two cheek tips inward. The owner ended the review step and accepted keeping the current concept set.

## Exact submitted prompts

### Front

```text
Crea un nuovo elmo Boneworn originale, spartano e aderente al teschio delle immagini 1 e 2. Usa la larghezza stretta e l'altezza del cranio vero come sagoma. Calotta in un pezzo solo che segue l'osso, guanciali stretti che rientrano verso la mascella, e un nasale verticale lungo e stretto che divide la vista degli occhi e si ferma alla punta del naso. La bocca resta aperta. Evita una calotta larga a fungo, creste e ornamenti.

Mantieni esattamente lo stile semi-painted realistico e la texture di ferro invecchiato dell'immagine 3. Usa solo il materiale di quell'immagine, inclusa la pittura delle ombre sotto gli incastri e le abrasioni irregolari. Dai a ciascun guanciale due rivetti dipinti chiaramente visibili, circa 3% della larghezza massima dell'elmo ciascuno, proporzionati alla lamiera come nel ritaglio 4. Le teste tondeggianti opache stanno a filo della superficie, circondate da AO scura sfumata e stretta alla base. Riproduci la scala dei dettagli della diffuse del ritaglio. Mostra un unico frontale ortografico dell'elmo vuoto, centrato con margini generosi su grigio uniforme.
```

### Left profile

```text
Ruota l'identico elmo approvato della prima immagine di 90 gradi e mostra il profilo sinistro ortografico, con il nasale rivolto a sinistra. La seconda immagine è il profilo esatto del teschio Boneworn: usalo solo per la profondità e la curva della nuca. Mantieni identici calotta stretta in un pezzo, quote verticali, nasale lungo, guanciale affusolato con due rivetti e ferro dipinto del frontale. Sul retro la lamiera segue la nuca con un orlo semplice. Nessuna nuova parte. Solo l'elmo vuoto, sfondo grigio e luce come il frontale, immagine quadrata alla stessa altezza in campo.
```

### First rear

```text
Mostra da dietro lo stesso elmo Boneworn delle prime due immagini. Prima immagine: frontale approvato, larghezza e altezza. Seconda: laterale esatto, profondità e punto in cui l'orlo sale sopra la nuca. La terza è il teschio Boneworn da dietro e serve solo per le proporzioni. Ruota a 180 gradi, vista posteriore ortografica perfettamente centrata. Calotta liscia stretta forgiata in un solo pezzo che copre tutta la parte posteriore del cranio, con l'orlo semplice mostrato nel laterale. Il nasale rimane nascosto. I guanciali allungati si intravedono sotto i due lati, senza rivetti aggiunti sulla schiena. Stesso ferro dipinto, stessa scala verticale, quadrato e stesso grigio uniforme. Mostra soltanto l'elmo vuoto, senza decorazioni o parti nuove.
```

### Rear with first nasal correction

```text
Correggi la prima immagine, il retro ortografico dell'elmo. Allinea le quote al frontale della seconda immagine e al profilo della terza. Sotto l'orlo centrale della nuca si deve vedere la sola punta inferiore del nasale, centrata, un pezzetto scuro di circa un decimo dell'altezza dell'elmo, con la punta alla stessa altezza che ha nel frontale. In basso le due punte dei guanciali devono rientrare verso il centro fino alle stesse posizioni e alla stessa altezza del frontale. Conserva sfondo, calotta, larghezza, finitura dipinta e vera vista da dietro della prima immagine.
```

### Selected rear

```text
Ritocca soltanto le tre punte visibili sotto la calotta nella prima immagine, che rimane una vista esattamente da dietro. Ingrandisci il tratto di nasale che sporge al centro sotto l'orlo: deve essere più del doppio dell'attuale lunghezza visibile, estendersi dall'orlo fino alla quota della punta del nasale nella seconda immagine e avere la stessa larghezza sullo schermo. Su 1254 pixel di altezza la punta finisce a y797, dal bordo a y690. I due guanciali finiscono a y1090 e rientrano fino a x520 e x734, come nella seconda immagine. Mantieni intatti inquadratura, sfondo, calotta e texture della prima immagine.
```
