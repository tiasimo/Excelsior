# Excelsior!

Enciclopedia Marvel personale: fumetti, film, serie, animazione. App Flutter per Android, uso personale e non commerciale.

## Com'è fatto

| Cartella | Cosa contiene |
| --- | --- |
| `app/` | L'app Flutter (temi, Home, Esplora, Uscite, Profilo, scheda opera) |
| `app/assets/themes.json` | Temi base ed evento (Classico 616, Doomsday...), scuri e chiari |
| `importer/` | Script Python che scaricano i dati dalle fonti e scrivono i JSON |
| `.github/workflows/data.yml` | Ogni notte importa i dati e li pubblica su GitHub Pages |
| `.github/workflows/build.yml` | Compila l'APK a ogni modifica dell'app |

I dati vengono pubblicati su `https://tiasimo.github.io/Excelsior/` e l'app li scarica da lì (con copia locale per l'uso offline).

## Secrets richiesti

Settings → Secrets and variables → Actions:

- `TMDB_TOKEN`: API Read Access Token di TMDB (film e serie)
- `COMICVINE_API_KEY`: chiave di Comic Vine (fumetti, fase successiva)
- `GEMINI_API_KEY`: traduzioni e riassunti (fase successiva)

Settings → Pages → Source: **GitHub Actions**.

## Aggiungere un tema evento

Aggiungi una voce in `app/assets/themes.json` con `start` (data di uscita) e `days`. Il workflow dati lo pubblica e l'app lo attiva da sola in quel periodo, senza aggiornare l'APK.

## Crediti

Dati e immagini di film e serie: [TMDB](https://www.themoviedb.org). Questo prodotto usa l'API di TMDB ma non è approvato o certificato da TMDB. App non ufficiale, non affiliata a Marvel o Disney.
