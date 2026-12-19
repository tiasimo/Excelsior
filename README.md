# Excelsior!

Enciclopedia Marvel personale: fumetti, film, serie, animazione. App Flutter per Android, uso personale e non commerciale.

## Com'è fatto

| Cartella | Cosa contiene |
| --- | --- |
| `app/` | L'app Flutter (temi, Home, Esplora, Uscite, Profilo, scheda opera) |
| `app/assets/themes.json` | Temi base ed evento (Classico 616, Doomsday...), scuri e chiari |
| `importer/import_screen.py` | Film e serie da TMDB |
| `importer/import_characters.py` | Personaggi: Marvel Database, Comic Vine, traduzione Gemini, crediti TMDB |
| `importer/characters.json` | Elenco dei personaggi da importare (aggiungine pure) |
| `.github/workflows/data.yml` | Ogni notte importa i dati e li pubblica su GitHub Pages |
| `.github/workflows/build.yml` | Compila l'APK a ogni modifica dell'app |

I dati vengono pubblicati su `https://tiasimo.github.io/Excelsior/` e l'app li scarica da lì (con copia locale per l'uso offline).

## Secrets richiesti

Settings → Secrets and variables → Actions:

- `TMDB_TOKEN`: API Read Access Token di TMDB (film e serie)
- `COMICVINE_API_KEY`: chiave di Comic Vine (immagini dei personaggi, poi fumetti)
- `GEMINI_API_KEY`: traduzione e riassunto in italiano delle biografie
- `GEMINI_MODEL` (facoltativo, come variabile d'ambiente): modello Gemini da usare

Settings → Pages → Source: **GitHub Actions**.

## Aggiungere un personaggio

Aggiungi una riga in `importer/characters.json`: `616` è il titolo della pagina sul Marvel Database, `mcu` quello della versione cinematografica (o `null`), `screen` i nomi da cercare nei crediti di film e serie, `cv` il nome inglese su Comic Vine se l'alias è in italiano.

## Aggiungere un tema evento

Aggiungi una voce in `app/assets/themes.json` con `start` (data di uscita) e `days`. Il workflow dati lo pubblica e l'app lo attiva da sola in quel periodo, senza aggiornare l'APK.

## Crediti

Dati e immagini di film e serie: [TMDB](https://www.themoviedb.org). Questo prodotto usa l'API di TMDB ma non è approvato o certificato da TMDB.
Biografie: [Marvel Database](https://marvel.fandom.com) su Fandom, licenza CC BY-SA. Immagini dei personaggi: [Comic Vine](https://comicvine.gamespot.com). App non ufficiale, non affiliata a Marvel o Disney.
