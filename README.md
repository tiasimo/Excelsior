# Excelsior!

Enciclopedia Marvel personale: fumetti, film, serie, animazione. App Flutter per Android, uso personale e non commerciale.

## Com'è fatto

| Cartella | Cosa contiene |
| --- | --- |
| `app/` | L'app Flutter (temi, Home, Esplora, Uscite, Profilo, scheda opera) |
| `app/assets/themes.json` | Temi base ed evento (Classico 616, Doomsday...), scuri e chiari |
| `importer/import_screen.py` | Film e serie da TMDB |
| `importer/import_characters.py` | Tutti i personaggi del Marvel Database (Terra-616, MCU, Ultimate), traduzione Gemini, crediti TMDB |
| `importer/import_wiki.py` | Team, luoghi, oggetti, veicoli, specie, eventi, realtà, autori e albi (serie e numeri) |
| `importer/export_translations.py` | Prepara i lotti da tradurre e aggiorna `meta.json` |
| `traduzioni/fatte/` | Traduzioni restituite da Gemini, inserite a ogni aggiornamento |
| `importer/characters.json` | Personaggi principali: nome e alias italiani, nomi da cercare nei crediti |
| `.github/workflows/data.yml` | Ogni notte importa i dati e li pubblica su GitHub Pages |
| `.github/workflows/build.yml` | Compila l'APK a ogni modifica dell'app |

I dati vengono pubblicati su `https://tiasimo.github.io/Excelsior/` e l'app li scarica da lì (con copia locale per l'uso offline).

## Secrets richiesti

Settings → Secrets and variables → Actions:

- `TMDB_TOKEN`: API Read Access Token di TMDB (film e serie)
- `COMICVINE_API_KEY`: chiave di Comic Vine (catalogo fumetti, fase successiva)
- `GEMINI_API_KEY`: traduzione e riassunto in italiano delle biografie
- `GEMINI_MODEL` (facoltativo, come variabile d'ambiente): modello Gemini da usare

Settings → Pages → Source: **GitHub Actions**.

## Personaggi

L'importatore prende tutte le pagine personaggio del Marvel Database nelle realtà Terra-616, MCU (Terra-199999) e Ultimate (Terra-1610); altre realtà si aggiungono con la variabile `REALITIES` (es. `Earth-10005`). Ogni notte scarica solo le pagine modificate e traduce in italiano fino a `TRANSLATE_BUDGET` schede, dai personaggi più importanti.

`importer/characters.json` serve solo per i personaggi principali: nome e alias in italiano, titoli delle pagine quando le versioni hanno nomi diversi (es. Natalia Romanova / Natalia Romanoff) e nomi da cercare nei crediti di film e serie.

## Tradurre con Gemini (app)

1. Apri `https://tiasimo.github.io/Excelsior/traduzioni/index.json` per vedere quanti lotti ci sono.
2. Scarica un lotto (es. `traduzioni/lotto-001.json`) e le istruzioni `traduzioni/ISTRUZIONI.txt`.
3. In Gemini incolla le istruzioni e allega il lotto; salva la risposta come `lotto-001.json`.
4. Carica il file in `traduzioni/fatte/` (Add file → Upload files) oppure passalo a Claude.

Il workflow riparte da solo e le schede tradotte non compaiono più nei lotti.

## Aggiungere un tema evento

Aggiungi una voce in `app/assets/themes.json` con `start` (data di uscita) e `days`. Il workflow dati lo pubblica e l'app lo attiva da sola in quel periodo, senza aggiornare l'APK.

## Crediti

Dati e immagini di film e serie: [TMDB](https://www.themoviedb.org). Questo prodotto usa l'API di TMDB ma non è approvato o certificato da TMDB.
Biografie: [Marvel Database](https://marvel.fandom.com) su Fandom, licenza CC BY-SA. Immagini dei personaggi: Marvel Database. App non ufficiale, non affiliata a Marvel o Disney.
