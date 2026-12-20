# Indonesia Palm Oil Trade & Production Analysis (2020–2024)

**Empirical trade, production, market-concentration, and price–volume variance analysis using MySQL 8, Python, and Power BI.**

- **Dashboard Export (PDF):** [`indonesia_palm_oil_trade_analysis.pdf`](./indonesia_palm_oil_trade_analysis.pdf) *(4 pages, `1920×1080` vector layout)*
- **Interactive Report:** [`indonesia_palm_oil_trade_analysis.pbix`](./indonesia_palm_oil_trade_analysis.pbix) *(template: [`.pbit`](./indonesia_palm_oil_trade_analysis.pbit))*

---

## Research Objectives

This study examines four structural dimensions of Indonesia’s palm oil sector between 2020 and 2024:

1. **Trade Balance & Value-Chain Composition:** To what extent do processed (refined and derivative) exports account for total palm complex export revenue?
2. **Supply Growth Attribution:** What share of domestic palm oil output is exported, and has supply growth been driven by land productivity (yield) or harvested area expansion?
3. **Market Concentration Risk:** How diversified is export demand at the aggregate level relative to individual processing stages?
4. **Revenue Variance Decomposition:** Were annual export revenue swings driven primarily by unit-value (price) movements or shipment volume changes?

---

## Key Empirical Findings

1. **Downstream Dominance *(All 7 HS Palm Complex Codes)*:**  
   Total export value reached **$22.32B** in 2024 (**-11.3% YoY**) and **$128.20B** cumulatively over 2020–2024, compared with **$12.87M** in cumulative imports (**99.99% net surplus**). The combined share of refined products and biodiesel (`derivative`) increased from **70.8% in 2020** to **84.9% in 2024**.
2. **Area Expansion vs. Yield Stagnation *(FAOSTAT + HS 151110/151190)*:**  
   Indonesia exported approximately **54.5%** of domestic palm oil output on a volume-weighted basis across 2020–2023. Over 2020–2024, **harvested area expanded by +8.1% (13.25 → 14.32 M ha)**, while estimated fresh fruit bunch (FFB) yield declined **-1.0% (17.13 → 16.97 t/ha; -8.0% relative to the 2021 peak of 18.43 t/ha)**.
3. **Aggregate Diversification vs. Single-Buyer Exposure *(All 7 HS Codes)*:**  
   Aggregate 2024 exports reached **146 destination markets** (`Top 3 = 42.1%`, `Top 5 = 53.3%`), with refined exports relatively dispersed (`Pakistan 14.7%`, `China 14.0%`, `India 8.2%`). By contrast, **crude palm oil (`HS 151110`) exhibited acute buyer concentration, with India accounting for 87.0% of export value in 2024** *(76.8% cumulatively over 2020–2024)*.
4. **Price-to-Volume Regime Shift *(HS 151110 + 151190, 2020–2024)*:**  
   Using a Laspeyres price / Paasche volume decomposition (`ΔV = (P₁ − P₀)·Q₀ + (Q₁ − Q₀)·P₁`), **revenue fluctuations during 2021–2023 were predominantly price-driven** (`2021`: **+$9.72B** price effect vs. -$0.32B volume; `2023`: **-$6.04B** price effect despite peak shipment volume of 26.13 Mt). In **2024**, unit values rose **+6.7% (+$1.52B)**, whereas **export volume contracted -17.2% (26.13 → 21.64 Mt, -$4.16B)**, resulting in a net **-$2.64B** revenue decline.

---

## Dashboard Preview

Inline previews of all four report pages are shown below; a printable vector export is available in [`indonesia_palm_oil_trade_analysis.pdf`](./indonesia_palm_oil_trade_analysis.pdf).

### 1. Overview — Value-Chain Composition & Trade Balance *(7 HS Codes)*
![Overview Dashboard](assets/01_overview.png)

### 2. Production vs. Export — Supply Growth Attribution *(HS 1511 + FAOSTAT)*
![Production vs Export Dashboard](assets/02_production_vs_export.png)

### 3. Buyers — Market Concentration & Stage Segmentation *(7 HS Codes, 2024)*
![Buyers Dashboard](assets/03_buyers.png)

### 4. Price vs. Volume — Realized Unit Value & YoY Variance Bridge *(HS 1511)*
![Price vs Volume Dashboard](assets/04_price_vs_volume.png)

| Page | Analytical Scope | Core Indicators |
| :---: | :--- | :--- |
| **1. Overview** | Export value, processing-stage share, and trade balance *(7 HS codes)* | `$22.32B` (2024), `-11.3%` YoY, `84.9%` refined + derivative, `$128.20B` 5Y |
| **2. Production vs. Export** | Domestic output vs. export volume (`Mt`) and area vs. yield *(HS 1511 + FAOSTAT)* | `54.5%` weighted export share, `14.32 M ha` (`+8.1%`), `16.97 t/ha` (`-1.0%`) |
| **3. Buyers** | Geographic concentration and Top-3 buyers per stage *(7 HS codes, 2024)* | `146` markets, `Top 3 = 42.1%`, `Top 5 = 53.3%`, India CPO `87.0%` |
| **4. Price vs. Volume** | Realized unit value (`US$/t`), volume (`Mt`), and YoY variance bridge *(HS 1511)* | `+56.0%` (2021 price), `-$6.04B` (2023 price), `-17.2%` / `-$4.16B` (2024 vol) |

---

## Data Architecture (Star Schema)

The Power BI semantic model restricts imports to **five normalized tables/views**, excluding raw staging tables and `World` aggregate rows (`is_world = 1`) to enforce a single transaction grain and prevent double-counting:

```mermaid
erDiagram
    dim_year ||--o{ v_trade_country : "ref_year (1:* Single)"
    dim_year ||--o{ fact_production : "year (1:* Single)"
    dim_hs_map ||--o{ v_trade_country : "hs_code (1:* Single)"

    dim_year {
        int year PK
    }
    dim_hs_map {
        char6 hs_code PK
        varchar product_name
        varchar product_family
        enum stage
        varchar fao_item
    }
    v_trade_country {
        int trade_id PK
        int ref_year FK
        enum flow
        char6 hs_code FK
        varchar partner_name
        decimal value_usd
        decimal weight_kg
        enum weight_source
    }
    fact_production {
        int prod_id PK
        int year FK
        varchar fao_item
        enum element
        varchar unit
        decimal value
        char1 flag
    }
```

*All calculated measures are centralized in a dedicated `_Measures` table. Redundant dimension attributes within `v_trade_country` are hidden in Report View to maintain a single filtering path through `dim_year` and `dim_hs_map`.*

---

## Data Quality Controls & Audit Results

1. **Trade Weight Imputation & Provenance (`0` missing weights across `1,641` records):**  
   In raw UN Comtrade data, `netWgt` is absent or zero on 19 records—including the **2024 World aggregate for `HS 151190`** (due to an unreported `netWgt` entry for China). Inspection verified that **100% of records contain non-estimated kilogram weights in `altQty`** (`altQtyUnitAbbr = 'kg'`, `isAltQtyEstimated = false`), including China 2024 (`2.36 Mt`) and World 2024 (`18.64 Mt`).  
   In [`palm_oil_clean_layer.sql`](./palm_oil_clean_layer.sql), `fact_trade` populates `weight_kg` using `COALESCE(NULLIF(net_wgt, 0), alt_qty)` and logs record provenance in **`weight_source`**:
   - `reported_net`: **1,606** records
   - `estimated_net`: **16** records *(UN Comtrade estimated net weights)*
   - `reported_alt_kg`: **19** records *(recovered from reported `altQty`)*
2. **Aggregate Reconciliation:**  
   Partner-level records (`1,571`) reconcile with reported World aggregate records (`70`) within **< $1.00** across every `(ref_year, flow, hs_code)` partition (`0` exceptions).
3. **Production Completeness & Source Reliability Flags:**  
   `fact_production` contains **30 records**, of which **3 records are `NULL`** (2024 processed production figures for *Palm oil*, *Palm kernels*, and *Oil of palm kernel*, not yet published by FAOSTAT). Source reliability flags are surfaced directly on Page 2:
   - **`A` (Official):** *Palm oil* Production (2020–2023)
   - **`X` (External organization):** *Oil palm fruit* Area harvested (2020–2024)
   - **`E` (Estimated):** *Oil palm fruit* FFB Yield (2020–2024; converted from `kg/ha` ÷ 1,000 to `t/ha`)

---

## Methodological Limitations

- **Product-Weight Export Ratio:** The export-to-production ratio (`~54.5%`) is an approximation based on traded product weight (`HS 151110 + 151190`) relative to FAOSTAT domestic palm oil output. It does not adjust for refining losses, inter-year inventory carryover, or domestic biodiesel conversion.
- **Unit-Value Proxy Bias:** Realized unit values (`value_usd / tonnes`) reflect average customs values rather than daily spot prices. Variations within `HS 151190` conflate benchmark price movements with sub-fraction composition changes (e.g., olein vs. stearin) and contract delivery lags.
- **HS Code Scope Alignment:** Pages 1 and 3 cover the full **7-code palm product complex**, whereas Pages 2 and 4 isolate **crude and refined palm oil (`HS 151110 + 151190`)** to align directly with FAOSTAT production definitions and price-volume comparability.
- **Source Estimation Uncertainty:** Harvested area (`flag = X`) and FFB yield (`flag = E`) rely on non-official external compilations and FAO estimates, respectively; trend interpretations emphasize directional stability rather than point-estimate precision.

---

## Policy Context

- **2021 CPO-to-Refined Shift:** Coincides with Indonesia’s progressive CPO export levy (`PMK 191/2020`), which strengthened incentives for domestic downstream refining.
- **2022 Volume Contraction at Peak Prices:** Reflects export restrictions enacted during the April–May 2022 temporary export ban and subsequent Domestic Market Obligation (`DMO`) requirements.
- **2023–2024 Volume Moderation:** Aligns with increased domestic **B35 biodiesel** mandate absorption alongside softer import volumes across major destination markets.

---

## Repository Structure

```text
├── assets/
│   ├── 01_overview.png                     # Inline dashboard preview — Page 1
│   ├── 02_production_vs_export.png         # Inline dashboard preview — Page 2
│   ├── 03_buyers.png                       # Inline dashboard preview — Page 3
│   └── 04_price_vs_volume.png              # Inline dashboard preview — Page 4
├── data/
│   ├── FAOSTAT_data_en_11-9-2026.csv
│   └── UNComtrade-trade-statistics-official-CAHS-20261109-1546.csv
├── theme/
│   └── palm_oil_light_theme.json           # Active light canvas theme (#F4F6F9)
├── .env.example                            # Database credential template (no secrets)
├── palm_oil_clean_layer.sql                # Clean layer, star-schema views, and DQ checks
├── data_input.py                           # Python CSV-to-MySQL ingestion script
├── indonesia_palm_oil_trade_analysis.pbix  # Final 4-page Power BI report
├── indonesia_palm_oil_trade_analysis.pbit  # Power BI report template
├── indonesia_palm_oil_trade_analysis.pdf   # Clean 4-page vector dashboard export
└── README.md
```

---

## Reproducibility

1. **Install Python dependencies:**
   ```bash
   pip install pandas pymysql python-dotenv
   ```
2. **Configure environment variables:**  
   Copy `.env.example` to `.env` and populate `MYSQL_PASSWORD` locally (`.env` is excluded via `.gitignore`).
3. **Ingest raw data and build the clean layer:**
   ```bash
   python data_input.py
   ```
   Execute [`palm_oil_clean_layer.sql`](./palm_oil_clean_layer.sql) in MySQL 8 to build `dim_hs_map`, `fact_trade`, `fact_production`, analytical views, and verification checks.
4. **Refresh the report:**  
   Open `indonesia_palm_oil_trade_analysis.pbix` in Power BI Desktop and refresh against the local `palm_oil` database.

---

## Data Sources

- **UN Comtrade Database** — Indonesia merchandise trade flows (HS, as reported), 2020–2024 (`HS 120710`, `151110`, `151190`, `151321`, `151329`, `230660`, `382600`).
- **FAOSTAT** — Crops and livestock products domain, Indonesia, 2020–2024 (*Palm oil*, *Oil palm fruit*, *Palm kernels*, *Oil of palm kernel*).
