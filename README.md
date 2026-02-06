Projekt č. 1: Procesor s jednoduchou instrukční sadou (INP)
Datum zadání: 10. 10. 2025
Termín odevzdání: 26. 11. 2025 23:59 (přes IS VUT)
Bodové hodnocení: max. 23 bodů
Autor zadání: Zdeněk Vašíček (L326)
1. Úvod
Cílem tohoto projektu je implementovat pomocí VHDL procesor, který bude schopen vykonávat program napsaný v rozšířené verzi jazyka BrainF*ck. Jazyk v základní verzi používá pouze osm jednoduchých příkazů a jedná se o výpočetně úplnou sadu.
Činnost procesoru
Procesor zpracovává 8-bitové znaky (operační kódy). Program i data jsou uložena ve stejné paměti o kapacitě 8192 položek (8-bitových). Paměť je chápána jako kruhový buffer.
Program: Začíná na adrese 0, vykonávání končí znakem @.
Data: Přístup přes ukazatel ptr.
Inicializace: Paměť je inicializována na nulu. Ukazatel ptr se před zahájením musí přesunout na adresu bezprostředně následující po znaku @.
Instrukční sada
Příkaz	Op. kód	Význam	Ekvivalent v C
>	0x3E	Inkrementace hodnoty ukazatele	ptr += 1;
<	0x3C	Dekrementace hodnoty ukazatele	ptr -= 1;
+	0x2B	Inkrementace hodnoty aktuální buňky	*ptr += 1;
-	0x2D	Dekrementace hodnoty aktuální buňky	*ptr -= 1;
[	0x5B	Je-li hodnota buňky nulová, skoč za odpovídající ]	while (*ptr) {
]	0x5D	Je-li hodnota buňky nenulová, skoč za odpovídající [	}
(	0x28	Začátek cyklu do-while	do {
)	0x29	Je-li hodnota buňky nenulová, skoč za odpovídající (	} while (*ptr)
.	0x2E	Vytiskni hodnotu aktuální buňky	putchar(*ptr);
,	0x2C	Načti hodnotu a ulož ji do aktuální buňky	*ptr = getchar();
0–9	0x30-39	Přepis aktuální buňky hex. hodnotou 0xV0	*ptr = 0xV0;
A–F	0x41-46	Přepis aktuální buňky hex. hodnotou 0xV0	*ptr = 0xV0;
@	0x40	Zastavení vykonávání programu	return;
2. Úkoly
Analýza instrukcí: Seznamte se s programem login.b. Vytvořte program, který vytiskne váš login. Snažte se využít všechny dostupné příkazy (kromě ,) a vytvořit co nejkratší kód.
Testovací prostředí: Zprovozněte prostředí na serveru fitkit-build a spusťte testy pomocí make.
Implementace procesoru: Do souboru cpu.vhd doplňte syntetizovatelný VHDL kód procesoru. Procesor musí být implementován jako FSM (automat).
Rozhraní procesoru
CLK: Hodinový signál (aktivní náběžná hrana).
RESET: Asynchronní nulování (při RESET=1 se nastaví PTR=0, PC=0).
EN: Povolení činnosti procesoru.
Paměťové rozhraní: DATA_ADDR (13 bitů), DATA_RDATA (8 bitů - čtení), DATA_WDATA (8 bitů - zápis), DATA_EN, DATA_RDWR (1=čtení, 0=zápis).
Vstup: IN_REQ (procesor žádá o data), IN_VLD (data na vstupu jsou platná), IN_DATA.
Výstup: OUT_BUSY (periferie je zaneprázdněna), OUT_WE (zápis na výstup), OUT_DATA.
3. Odevzdávání
Do IS VUT se odevzdávají tyto 4 soubory:
login.b – váš BrainF*ck program.
cpu.vhd – implementace procesoru.
log.txt – výpis z automatických testů (make > log.txt).
login.png – screenshot ze simulace (ukončení programu).
4. Návod k implementaci (Pseudokód)
Příkaz / Stav	Pseudokód
Výchozí stav	PC ← 0, PTR ← 0, CNT ← 0, READY ← 0, DONE ← 0
Inicializace	Najdi @ v paměti: PTR ← pozice(@) + 1, READY ← 1
>	PTR ← PTR + 1, PC ← PC + 1
<	PTR ← PTR - 1, PC ← PC + 1
+	tmp ← mem[PTR], mem[PTR] ← tmp + 1, PC ← PC + 1
.	while (OUT_BUSY); OUT_DATA ← mem[PTR], PC ← PC + 1
[	PC ← PC + 1; if (mem[PTR] == 0) { CNT ← 1; while (CNT > 0) { PC++; if (mem[PC] == '[') CNT++; else if (mem[PC] == ']') CNT--; } }
@	DONE ← 1
(Poznámka: Kompletní pseudokód pro všechny instrukce naleznete v Tabulce 1 originálního zadání.)
5. Testování a simulace
Prostředí inicializujete následovně:
code
Bash
# Vytvoření prostředí
python3.12 -m venv env
source env/bin/activate
curl https://www.fit.vut.cz/person/vasicek/public/inp25/zadani.zip | jar xv
pip install -r zadani/requirements.txt

# Spuštění testů
cd zadani/test
make

# Spuštění konkrétního testu v simulátoru Questa
TESTCASE=test_reset make questa
Hodnocení
Kompletní implementace: až 17 bodů.
Program v BrainF*ck (login.b): 1 bod.
Dokumentace/Simulace: 3 body.
Nepovinná část (HW): 2 bonusové body.
Tento dokument slouží jako přepis oficiálního zadání předmětu INP (2025/2026).