# Prices, wages and money in the late Republic (research notes)

Status: first pass, 2026-12-05. Written for GAME_DESIGN.md 2.4 ("Prices, wages and the cost of bread and grain. Use ranges with sources, not invented numbers").
Used so far (2026-12-05): money is now counted in asses, with a loaf at about 2 asses and labour at about 12 asses a day (proposals 1-3 in section 6). Everything else is left for tuning and polish.

## How to read this

Every figure has a **confidence** label:

- **Checked**: I (Claude) read the ancient text itself, in Latin or a published translation, and quote it below.
- **Secondary**: reported by modern reference works or scholars, but I did not read the ancient text myself.
- **Inference**: my own calculation or estimate from other figures. It is not a historical fact. Treat it as a game-design starting point.

Abbreviation: **HS** = sesterces (sestertii), the Romans' own abbreviation.

---

## 1. Coins and exchange rates

| Coin | Value | Confidence | Source |
|---|---|---|---|
| as (bronze) | the everyday small coin | Secondary | general |
| sestertius (HS) | 4 asses | Secondary | follows from the denarius = 16 asses |
| denarius (silver) | 16 asses (= 4 HS) from about 141 BC; 10 asses before that | Secondary | Crawford, *Roman Republican Coinage*, as cited by Museums Victoria and others; ancient source Pliny, *Natural History* 33.45 (not read: the pages failed to load) |

Notes:
- The change from 10 to 16 asses happened at the very start of the game's era (140 BC). A start year before about 141 BC would need the older rate. One recent proposal dates the change to 147 BC (cited in an *Arctos* article). VERIFY.
- Pliny reportedly says soldiers' pay was still counted at 10 asses to the denarius after the change. I saw this only in a summary, not in the text. VERIFY.
- Large sums (rents, fortunes, census ratings) were normally reckoned in **sesterces**. Everyday shopping was in **asses**.

---

## 2. Grain

### 2.1 Measures
- **Modius**: a dry measure of roughly **8.6–8.7 litres** (estimates run 8–9 L; surviving measuring vessels vary). **Secondary.**
- A modius of wheat weighs roughly **6.5 kg**. **Inference** from volume × grain density, and consistent with the common estimate that 5 modii ≈ 33 kg.

### 2.2 The subsidised grain of the grain laws (Rome)
- **6⅓ asses per modius**, monthly, for citizens in Rome. Set by Gaius Gracchus's grain law (*lex Sempronia frumentaria*, 123 BC). **Secondary.** The figure is well established, but no source for the law is contemporary (Garnsey & Rathbone, *JRS* 1985).
- The usual monthly ration is **5 modii per recipient** (about 33 kg). **Secondary.**
- This was described as **a little more than half the market price**. **Secondary** (Smith's *Dictionary*, 1875, via Thayer).
- Later history (dates and details **Secondary**, VERIFY each before use):
  - The law was changed or cut back after Gracchus (the *lex Octavia*).
  - It was renewed by the *lex Terentia Cassia* (73 BC) at the same price.
  - The grain was made **free** under Clodius (58 BC). (Not checked in this pass.)

### 2.3 Market prices: the best Republican evidence, Sicily, 73–71 BC
Cicero's speeches against Verres, governor of Sicily (*In Verrem* 2.3), are the richest source. **Checked** (Greenwood translation, attalus.org):

| What | Price per modius of wheat | Section |
|---|---|---|
| Price fixed by law/Senate for grain the governor bought | **3½ HS** | §174 ("the legal price was 3½ sesterces a modius") |
| Senate's allowance for the governor's household grain | **4 HS** wheat, **2 HS** barley | §188, §195 |
| Actual market price in Sicily under Verres | **2 HS, or 3 at most** | §174, §189, §194 |
| What Verres extorted instead | 12 HS (and 8 HS as a requisition charge) | §188–189, §194, §197 |

Cautions:
- These are prices **in Sicily**, a grain-exporting province, around **harvest and in good years**. Grain in **Rome** cost more (transport, and the city's huge demand), and it spiked in shortages. A modern study (Jasny, 1944) argues the usual reading of these prices is too low.
- Cicero was prosecuting Verres, so he had reason to make Verres's demands look outrageous. The fixed legal prices are the safest figures.

### 2.4 What grain cost in Rome
- No direct, checked Republican figure found for the ordinary Rome market price.
- **Inference**: if 6⅓ asses was "a little more than half the market price", the Rome market price around 123 BC was roughly **12 asses (3 HS) per modius** in a normal year. That fits the Sicilian figures plus transport. In a shortage it could be several times that.

---

## 3. Bread

- **No checked Republican price for a loaf was found.** This is the biggest gap.
- From Pompeii (1st century AD, so about 120+ years after the game's era), household expense lists scratched on walls (e.g. *CIL* IV 5380) give bread prices in asses, often cited as about **2 asses** for a loaf or a day's bread. **Secondary**, wrong era, and the reading of that inscription is disputed (Caruso & Solin). Use only as a rough cross-check.
- Most poor Romans may have eaten grain as porridge (*puls*) or baked their own bread, as much as they bought loaves. VERIFY; it matters for whether the game's "bakery" is the main way people eat.
- **Inference for the game**: a modius of wheat (~6.5 kg) makes roughly 8–9 kg of bread. At about 12 asses per modius, the grain in a ~0.5 kg loaf costs well under 1 as. With the miller's and baker's costs and profit, a loaf costing **about 1–2 asses** in a normal year is a defensible game figure. Mark it **SIMPLIFIED / inference** in the data.

---

## 4. Wages and pay

| Who | Amount | Confidence | Source |
|---|---|---|---|
| Unskilled labourer | **12 asses**, generally read as a day's earnings | Checked (text), reading Secondary | Cicero, *Pro Q. Roscio Comoedo* 28: "illa membra merere per se non amplius poterant duodecim aeris" ("those limbs by themselves could not earn more than twelve asses"). The sentence does not say "per day"; reading it as a daily wage is the usual modern interpretation. VERIFY with a modern commentary. Speech c. 76–66 BC. |
| Legionary soldier, mid-2nd century BC | 2 obols a day (about ⅓ denarius) | Secondary | Polybius 6.39 (not read myself). How this converts to asses is disputed. |
| Legionary soldier after Caesar | Pay **doubled** | Checked (no amount given) | Suetonius, *Julius* 26.3: "He doubled the pay of the legions for all time." Modern works give 225 denarii a year after the doubling; the conversion is disputed. |

Notes:
- Soldiers also had deductions for food and kit, and received booty, so pay alone is a poor guide to their income.
- **Inference**: 12 asses a day buys about one modius of grain at the inferred Rome market price, enough to feed one adult for about 6 days. A labourer with a family, rent and irregular work was close to the edge. That is the "honestly hard" poverty the design (4.8) asks for.

---

## 5. Rent in Rome (per year)

| Who | Rent | Confidence | Source |
|---|---|---|---|
| Sulla as a poor young man (c. 100 BC), lower rooms of a lodging house | **3,000 HS** | Checked (translation) | Plutarch, *Sulla* 1.4: a freedman was "renting the upper rooms at two thousand sesterces, and Sulla the lower rooms at three thousand." |
| A freedman, upper rooms of the same house | **2,000 HS** | Checked (translation) | same |
| Caesar's rent relief, c. 48–47 BC | remitted a year's rent for tenants paying **up to 2,000 HS in Rome** (500 HS elsewhere in Italy) | Checked (translation) | Suetonius, *Julius* 38 |
| Caelius, a young man of the elite, Palatine (56 BC) | prosecution claimed **30,000**; Cicero says about **10,000** | Checked (Latin) | Cicero, *Pro Caelio* 17 ("triginta milibus dixistis eum habitare" ... "decem, ut opinor, milibus"); unit not stated, presumably HS |

Notes:
- Caesar's relief suggests 2,000 HS a year was the ceiling for "ordinary" tenants in Rome. Upper-floor rooms in a tenement (*insula*) could be much cheaper. Upper floors were cheaper because they were less safe and less convenient.
- **Inference**: 2,000 HS = 8,000 asses a year, about 22 asses a day. That is more than a labourer's 12 asses, so the poorest must have rented far smaller and cheaper space, shared it, or lived as dependants. Sources agree rents in Rome were high.

---

## 6. What this means for the game (proposals, not history)

These are suggestions for the owner to decide on. They would replace the placeholders in `data/economy.json`.

1. **Use asses for everyday money** (bread, wages, small gifts). Show large sums (rent, fortunes, bribes) in **sesterces**, as Romans did. The game can store everything in asses internally and display HS where natural.
2. **Bread**: about **1–2 asses** a loaf in a normal year (inference). Shortages push it several times higher.
3. **Day labour**: about **12 asses a day** (Cicero). A half-day shift pays about **6 asses**.
4. **Subsidised grain** (when the grain law is in force): **6⅓ asses per modius**, up to 5 modii a month, for citizens only. This could later be a real, date-tagged law replacing the demo "Public Grain Dole".
5. **Grain on the market**: about **12 asses per modius** normally (inference), rising sharply in shortages.
6. **Rent**: up to about **2,000 HS a year** for ordinary tenants in Rome, much less for a poor upper-floor room. Rent is not in the game yet.
7. Starting money for the four stations must be rethought in these units. That needs census property thresholds (not yet researched, see below).

## 7. Not yet researched

- **Census thresholds**: the equestrian rating (often given as 400,000 HS for the late Republic) and the classes below it. Needed for 3.1 and for starting money.
- Prices of other goods: wine, oil, clothing, tools. Cato's *On Agriculture* (c. 160 BC) has some.
- Prices of enslaved people: depends on the OPEN slavery questions (GAME_DESIGN.md 4.7).
- How poor Romans actually ate: bought bread, home-baked bread, or porridge.
- Interest rates and debt.

## Sources consulted

Ancient texts (read):
- Cicero, *Pro Q. Roscio Comoedo* 28, Latin: https://www.thelatinlibrary.com/cicero/rosccom.shtml
- Cicero, *In Verrem* 2.3 §§172–203, Greenwood translation: https://www.attalus.org/cicero/verres23_4.html
- Cicero, *Pro Caelio* 17–18, Latin: https://www.thelatinlibrary.com/cicero/cael.shtml
- Plutarch, *Sulla* 1, Loeb translation: https://penelope.uchicago.edu/Thayer/E/Roman/Texts/Plutarch/Lives/Sulla*.html
- Suetonius, *Julius* 26 and 38, Loeb translation: https://penelope.uchicago.edu/Thayer/E/Roman/Texts/Suetonius/12Caesars/Julius*.html

Modern and reference works (via search results, not read in full):
- Museums Victoria, denarius retariffing citing Crawford, *RRC*: https://collections.museumsvictoria.com.au/items/68395
- Roman Republican coinage overview: https://wikipedia.com/wiki/Roman_Republican_coinage
- *Arctos* article on the date of the retariffing: https://journal.fi/arctos/article/download/85959/44825/130525
- Garnsey & Rathbone, "The Background to the Grain Law of Gaius Gracchus", *JRS* 75 (1985): https://doi.org/10.2307/300649
- Smith's *Dictionary of Greek and Roman Antiquities*, "Frumentariae Leges": https://penelope.uchicago.edu/Thayer/E/Roman/Texts/secondary/SMIGRA*/Frumentariae_Leges.html
- Jasny, "Wheat prices and milling costs in classical Rome" (1944): https://ageconsearch.umn.edu/record/142822/files/wheat-1944-03-20-04.pdf
- Roman units of measurement (modius): https://www.wikipedia.org/wiki/Sester ; https://www.britannica.com/topic/modius
- Pay of the Roman army: https://www.Wikipedia.org/wiki/Pay_(Roman_army) ; Smith's *Dictionary*, "Stipendium": https://penelope.uchicago.edu/Thayer/E/Roman/Texts/secondary/SMIGRA%2A/Stipendium.html
- Pompeii expense graffiti: https://www.cambridge.org/core/product/E39629AEDBD9B9FBB4643B64EB90EA8D ; https://roger-pearse.com/weblog/2019/10/22/bread-for-slaves-2-an-ancient-shopping-list-from-pompeii
