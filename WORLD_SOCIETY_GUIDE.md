# World and Society Guide (0.7.0)

## Time and weather
A year is 12 months of 5 days (60 days), so a season lasts 15 days. A week is 7 days. A game day is 48 real minutes. The date, weather and temperature are at the top left. Rain, storms and typhoons dim the light, slow travel and change harvests and fire risk.

## Society (runs once a game day, wherever you are)
| System | What happens |
|---|---|
| Government | pays road upkeep; each month raises or lowers taxes, benefit and minimum wage to suit the treasury |
| Population | children are born to couples, the very old die, new households move into empty homes |
| Construction | unused houses are rebuilt as 12-home apartments using local or imported materials |
| Disasters | typhoons and rare earthquakes damage businesses and farm stock and injure someone; the government gives relief |
| Community | a weekly festival lifts spirits and builds friendships |
| Work | education raises pay; poor health lowers output |

News and policy are under **Life**.

## Closing the app
Nothing runs while the app is closed or suspended. When you leave, the game saves automatically. When you return, it replays up to **two game days** (96 real minutes of absence or more) at the simplest level of detail, with a progress message. Your character's needs stay as you left them; rent and bills still apply. Absences under one real minute are ignored.

The automatic save is separate from **Menu > Save**. It is loaded at start-up.

## Screen edges
If a phone cuts text off, raise `PANEL_MARGIN_SIDE` or `EDGE` at the top of `src/ui/hud.gd`.
