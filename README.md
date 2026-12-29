<div align="center">

<img src="icon.png" width="140" alt="Copper">

# Copper Ragdoll

Kreslená ragdoll hra s Copperem pro Android. Můžeš se o něj starat, nebo ho pořádně potrápit.

**Verze 1.0 · Godot 4.3 · Android · čeština**

</div>

> [!WARNING]
> Hra obsahuje kreslenou krev, násilí a mučení. Není vhodná pro děti.

| Menu | Chata | Mučírna | Kuchyně |
|:---:|:---:|:---:|:---:|
| <img src="docs/menu.jpg" width="200" alt="Hlavní menu"> | <img src="docs/chata.jpg" width="200" alt="Copper v chatě"> | <img src="docs/mucirna.jpg" width="200" alt="Copper v mučírně"> | <img src="docs/kuchyne.jpg" width="200" alt="Kuchyně"> |

## Co ve hře je

- **Živý Copper:** mluví, pláče, prosí, dostává hlad a žízeň, usíná a drží se za místo, které ho bolí.
- **42 nástrojů** ve dvou lištách, Items a Torture.
- **Ragdoll fyzika:** Coppera můžeš chytit, vést, hodit i rozebrat na kusy.
- **Dvě místnosti:** útulná chata a mučírna.
- **Pohled za hráče:** chodíš po místnosti, bereš věci do ruky a házíš je.
- **Kuchyně, úkoly a galerie** s vlastními fotkami.

## Nástroje

| Lišta | Skupina | Nástroje |
|---|---|---|
| Items | Ruce | Ruka, Manipulace, Strojek |
| Items | Jídlo | Krmení, Krev, Kopie |
| Items | Péče | Ošetřit, Operace, Skalpel |
| Torture | Bití | Pěst, Facka, Kladivo, Natahování |
| Torture | Ostré | Nůž, Nůžky, Sekera, Pila, Bruska |
| Torture | Zbraně | Pistole, Brokovnice, AKM, Raketomet, Dynamit |
| Torture | Chemie | Kyselina, Radiace, Nafukovač, Injekce, Rozpouštědlo |
| Torture | Živly | Oheň, Elektřina, Vana, Zatopit |
| Torture | Stroje | Lis, Válec, Mikrovlnka, Mrazák, Mlýnek, Gilotina |
| Torture | Pouta | Klec, Provaz, Sáček, Pes |

## Ovládání

| Dotyk | Co udělá |
|---|---|
| Ťuknutí na Coppera | použije vybraný nástroj |
| Tah prstem | otáčí kameru |
| Dva prsty | přibližují a oddalují |
| Tlačítko s okem | schová ovládání |
| Tlačítko s bublinou | příkazy: Lehni, Sedni, Ke mně, Vstaň, Zůstaň, Na stůl, Jiskry, Vyrvi si to |

## Jak hru spustit

1. Stáhni si tento projekt a [Godot 4.3](https://godotengine.org/download/archive/4.3-stable/).
2. V Godotu otevři soubor `project.godot` a počkej, než se načtou soubory.
3. Stiskni **F5**.

APK vytvoříš přes *Project → Export → Android*. Funguje na 64bitových telefonech (arm64).

## Složky

| Složka | Obsah |
|---|---|
| `scripts/` | kód hry |
| `assets/` | modely, textury, hlasy, zvuky, ikony a písma |
| `docs/` | obrázky pro tuto stránku |

## Autoři a licence

- **Hra a postava Copper:** Hopsy21
- **3D model Copper:** 457R4L_xX (Sketchfab), licence [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), upravený pro hru
- **Hlasy:** ElevenLabs
- **Písmo Baloo 2:** licence SIL OFL, text je v `assets/fonts/OFL_Baloo2.txt`
- **Většina ikon:** Noto Color Emoji (Google), licence SIL OFL
- **Programování:** s pomocí Claude Code
