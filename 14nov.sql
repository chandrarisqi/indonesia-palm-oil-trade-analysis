-- Active: 1793905628636@@127.0.0.1@3306@palm_oil
-- Active: 1793905628636@@127.0.0.1@3306@chan_porto
-- =====================================================
-- Palm Oil Analysis: clean layer built from the raw tables
-- Raw tables (loaded by data_input.py) are NOT modified:
--   comtrade_trade_flows, faostat_palm_production
-- Safe to re-run: clean tables and views are dropped and rebuilt.
-- =====================================================
USE palm_oil;

-- Sanity check on raw data first (expect 1641 and 45)
SELECT 'comtrade raw' AS tbl, COUNT(*) AS n FROM comtrade_trade_flows
UNION ALL
SELECT 'faostat raw', COUNT(*) FROM faostat_palm_production;

-- -----------------------------------------------------
-- Drop in dependency order
-- -----------------------------------------------------
DROP VIEW  IF EXISTS v_trade_balance;
DROP VIEW  IF EXISTS v_trade_world;
DROP VIEW  IF EXISTS v_trade_country;
DROP TABLE IF EXISTS fact_trade;
DROP TABLE IF EXISTS fact_production;
DROP TABLE IF EXISTS dim_hs_map;

-- -----------------------------------------------------
-- 1. dim_hs_map
-- -----------------------------------------------------
CREATE TABLE dim_hs_map (
  hs_code         CHAR(6)       NOT NULL,
  product_name    VARCHAR(100)  NOT NULL,
  product_family  VARCHAR(40)   NOT NULL,
  stage           ENUM('raw','refined','derivative','byproduct') NOT NULL,
  fao_item        VARCHAR(50)   NULL COMMENT 'matching FAOSTAT item, NULL if none',
  PRIMARY KEY (hs_code)
) ENGINE=InnoDB;


INSERT INTO dim_hs_map (hs_code, product_name, product_family, stage, fao_item) VALUES
('120710', 'Palm nuts and kernels',                  'Kernels & Byproduct', 'raw',        'Palm kernels'),
('151110', 'Palm oil, crude (CPO)',                  'Palm Oil',            'raw',        'Palm oil'),
('151190', 'Palm oil, refined and fractions',        'Palm Oil',            'refined',    'Palm oil'),
('151321', 'Palm kernel oil, crude',                 'Palm Kernel Oil',     'raw',        'Oil of palm kernel'),
('151329', 'Palm kernel oil, refined and fractions', 'Palm Kernel Oil',     'refined',    'Oil of palm kernel'),
('230660', 'Palm kernel cake (residue)',             'Kernels & Byproduct', 'byproduct',  NULL),
('382600', 'Biodiesel',                              'Biodiesel',           'derivative', NULL);

-- -----------------------------------------------------
-- 2. fact_trade (from comtrade_trade_flows)
-- -----------------------------------------------------
CREATE TABLE fact_trade (
  trade_id      INT UNSIGNED       NOT NULL AUTO_INCREMENT,
  ref_year      SMALLINT UNSIGNED  NOT NULL,
  flow          ENUM('Export','Import') NOT NULL,
  hs_code       CHAR(6)            NOT NULL,
  partner_code  SMALLINT UNSIGNED  NOT NULL COMMENT '0 = World (total row)',
  partner_iso   CHAR(3)            NULL,
  partner_name  VARCHAR(100)       NOT NULL,
  is_world      TINYINT(1)         NOT NULL DEFAULT 0,
  value_usd     DECIMAL(18,2)      NOT NULL,

  weight_kg      DECIMAL(18,2) NOT NULL COMMENT 'net_wgt if >0, else alt_qty in kg',
  weight_source  ENUM('reported_net','estimated_net','reported_alt_kg') NOT NULL,
  PRIMARY KEY (trade_id),
  UNIQUE KEY uq_trade (ref_year, flow, hs_code, partner_code),
  KEY idx_trade_hs (hs_code),
  KEY idx_trade_partner (partner_code),
  CONSTRAINT fk_trade_hs FOREIGN KEY (hs_code) REFERENCES dim_hs_map (hs_code),
  CONSTRAINT chk_trade_year  CHECK (ref_year BETWEEN 2020 AND 2024),
  CONSTRAINT chk_trade_value CHECK (value_usd >= 0)
) ENGINE=InnoDB;

INSERT INTO fact_trade
  (ref_year, flow, hs_code, partner_code, partner_iso, partner_name,
    is_world, value_usd, weight_kg, weight_source)
SELECT
  ref_year,
  flow_desc,
  CAST(cmd_code AS CHAR(6)),
  partner_code,
  partner_iso,
  partner_desc,
  (partner_code = 0),
  primary_value,
  COALESCE(
    NULLIF(net_wgt, 0),
    CASE WHEN alt_qty_unit_abbr = 'kg' THEN NULLIF(alt_qty, 0) END
  ),
  CASE
    WHEN net_wgt > 0 AND is_net_wgt_estimated = 1 THEN 'estimated_net'
    WHEN net_wgt > 0 THEN 'reported_net'
    WHEN alt_qty_unit_abbr = 'kg' AND alt_qty > 0 THEN 'reported_alt_kg'
  END
FROM comtrade_trade_flows;

-- -----------------------------------------------------
-- 3. fact_production (from faostat_palm_production)
--    Extraction Rate rows are dropped (all empty in this download)
-- -----------------------------------------------------
CREATE TABLE fact_production (
  prod_id    INT UNSIGNED       NOT NULL AUTO_INCREMENT,
  year       SMALLINT UNSIGNED  NOT NULL,
  fao_item   VARCHAR(50)        NOT NULL,
  element    ENUM('Production','Area harvested','Yield') NOT NULL,
  unit       VARCHAR(20)        NOT NULL COMMENT 'as given by FAOSTAT',
  value      DECIMAL(18,2)      NULL COMMENT 'NULL = no data, never 0',
  flag       CHAR(1)            NULL COMMENT 'A official, E estimated, X external org',
  PRIMARY KEY (prod_id),
  UNIQUE KEY uq_prod (year, fao_item, element),
  CONSTRAINT chk_prod_year CHECK (year BETWEEN 2020 AND 2024)
) ENGINE=InnoDB;

-- INSERT INTO fact_production (year, fao_item, element, unit, value, flag)
-- SELECT year, item, element, unit, ROUND(value, 2), flag
-- FROM faostat_palm_production
-- WHERE element IN ('Production', 'Area harvested', 'Yield');

-- TRUNCATE TABLE fact_production;

INSERT INTO fact_production (year, fao_item, element, unit, value, flag)
SELECT
  f.year,
  f.item,
  f.element,
  COALESCE(
    f.unit,
    (SELECT MAX(f2.unit)
     FROM faostat_palm_production f2
     WHERE f2.item = f.item AND f2.element = f.element)
  ) AS unit,
  ROUND(f.value, 2),
  f.flag
FROM faostat_palm_production f
WHERE f.element IN ('Production', 'Area harvested', 'Yield');


SELECT COUNT(*) AS total_rows, SUM(value IS NULL) AS null_rows FROM fact_production;  -- 30 dan 3
SELECT fao_item, element, year, unit, value FROM fact_production WHERE value IS NULL;
-- -----------------------------------------------------
-- 4. Views
-- -----------------------------------------------------
CREATE VIEW v_trade_country AS            -- per-country rows only
SELECT t.*, h.product_name, h.product_family, h.stage
FROM fact_trade t JOIN dim_hs_map h USING (hs_code)
WHERE t.is_world = 0;

CREATE VIEW v_trade_world AS              -- World total rows only
SELECT t.*, h.product_name, h.product_family, h.stage
FROM fact_trade t JOIN dim_hs_map h USING (hs_code)
WHERE t.is_world = 1;

CREATE VIEW v_trade_balance AS            -- export - import per HS code and year
SELECT ref_year, hs_code, product_name, stage,
       SUM(CASE WHEN flow = 'Export' THEN value_usd ELSE 0 END)  AS export_usd,
       SUM(CASE WHEN flow = 'Import' THEN value_usd ELSE 0 END)  AS import_usd,
       SUM(CASE WHEN flow = 'Export' THEN value_usd ELSE -value_usd END) AS balance_usd
FROM v_trade_world
GROUP BY ref_year, hs_code, product_name, stage;

-- -----------------------------------------------------
-- 5. Checks after running (expected values in comments)
-- -----------------------------------------------------
SELECT COUNT(*) AS trade_rows,  SUM(is_world) AS world_rows FROM fact_trade;      -- 1641 and 70
SELECT COUNT(*) AS prod_rows,   SUM(value IS NULL) AS null_rows FROM fact_production; -- 30 and 3

-- Country rows should add up to the World row (difference ~0)
SELECT c.ref_year, c.flow, c.hs_code,
       ROUND(c.country_sum - w.world_value, 2) AS diff
FROM (SELECT ref_year, flow, hs_code, SUM(value_usd) AS country_sum
      FROM v_trade_country GROUP BY ref_year, flow, hs_code) c
JOIN (SELECT ref_year, flow, hs_code, SUM(value_usd) AS world_value
      FROM v_trade_world GROUP BY ref_year, flow, hs_code) w
  USING (ref_year, flow, hs_code)
WHERE ABS(c.country_sum - w.world_value) > 1;                                     -- expect 0 rows

-- Weight completeness check (expect 0 NULL/zero rows)
SELECT COUNT(*) AS null_weights
FROM fact_trade
WHERE weight_kg IS NULL OR weight_kg <= 0;

-- Breakdown by weight source (expect: reported_net=1606, estimated_net=16, reported_alt_kg=19)
SELECT weight_source, COUNT(*) AS rows_n
FROM fact_trade
GROUP BY weight_source;

-- Verify complete 2020-2024 volume and unit value (expect 2024 HS 151190 = 18.642 Mt @ $929.70/t)
SELECT ref_year, hs_code,
        ROUND(value_usd / 1e9, 3) AS value_usd_bn,
        ROUND(weight_kg / 1e9, 3) AS volume_mt,
        ROUND(value_usd / (weight_kg / 1000.0), 2) AS unit_value_usd_per_t,
        weight_source
FROM v_trade_world
WHERE flow = 'Export' AND hs_code IN ('151110', '151190')
ORDER BY ref_year, hs_code;

-- Country names should show correct accents
SELECT DISTINCT partner_name FROM fact_trade
WHERE partner_name LIKE '%rkiye%' OR partner_name LIKE '%te d%';

-- 1. Pastikan 0 baris berat kosong dan cek distribusi weight_source
SELECT weight_source, COUNT(*) AS rows_n
FROM fact_trade
GROUP BY weight_source;
-- Ekspektasi: reported_alt_kg = 19, estimated_net = 16, reported_net = 1606 (total = 1641)

SELECT COUNT(*) AS null_weights
FROM fact_trade
WHERE weight_kg IS NULL OR weight_kg <= 0;
-- Ekspektasi: 0

-- 2. Pastikan 2024 HS 151190 (Refined PO) sekarang punya volume penuh
SELECT ref_year, hs_code,
        ROUND(value_usd / 1e9, 3) AS value_usd_bn,
        ROUND(weight_kg / 1e9, 3) AS volume_mt,
        ROUND(value_usd / (weight_kg / 1000.0), 2) AS unit_value_usd_per_t,
        weight_source
FROM v_trade_world
WHERE flow = 'Export' AND hs_code IN ('151110', '151190')
ORDER BY ref_year, hs_code;
-- Ekspektasi 2024 HS 151190: value_usd_bn = 17.331, volume_mt = 18.642, unit_value_usd_per_t = 929.70, weight_source = reported_alt_kg