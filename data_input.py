"""Load the FAOSTAT and UN Comtrade CSVs (in the "data" folder) into MySQL.

Edit the CONFIG section below, then just run:  python data_input.py
Tables are dropped and recreated, so re-running will not duplicate rows.
"""
import os
import re
from pathlib import Path

from dotenv import load_dotenv
import pandas as pd
import pymysql

load_dotenv()

DB_HOST = os.getenv("MYSQL_HOST", "localhost")
DB_PORT = int(os.getenv("MYSQL_PORT", "3306"))
DB_USER = os.getenv("MYSQL_USER", "root")
DB_PASSWORD = os.getenv("MYSQL_PASSWORD", "")
DB_NAME = os.getenv("MYSQL_DB", "palm_oil")

if not DB_PASSWORD:
    raise SystemExit("Please set MYSQL_PASSWORD environment variable first")

DATA_DIR = Path(__file__).resolve().parent / "data"
COMTRADE_FILE = DATA_DIR / "UNComtrade-trade-statistics-official-CAHS-20261109-1546.csv"
FAOSTAT_FILE = DATA_DIR / "FAOSTAT_data_en_11-9-2026.csv"


def snake(name: str) -> str:
    name = re.sub(r"\(([^)]*)\)", r"\1", name)           # "Area Code (M49)" -> "Area Code M49"
    name = re.sub(r"[^0-9A-Za-z]+", "_", name).strip("_")
    name = re.sub(r"(?<=[a-z0-9])(?=[A-Z])", "_", name)   # camelCase -> snake_case
    return name.lower()


FAO_TYPES = {
    "domain_code": "VARCHAR(10)", "domain": "VARCHAR(100)",
    "area_code_m49": "INT", "area": "VARCHAR(100)",
    "element_code": "INT", "element": "VARCHAR(100)",
    "item_code_cpc": "DECIMAL(10,2)", "item": "VARCHAR(150)",
    "year_code": "SMALLINT", "year": "SMALLINT",
    "unit": "VARCHAR(20)", "value": "DOUBLE",
    "flag": "VARCHAR(5)", "flag_description": "VARCHAR(150)", "note": "VARCHAR(255)",
}

COMTRADE_TYPES = {
    "type_code": "CHAR(1)", "freq_code": "CHAR(1)", "ref_period_id": "INT",
    "ref_year": "SMALLINT", "ref_month": "TINYINT", "period": "INT",
    "reporter_code": "INT", "reporter_iso": "CHAR(3)", "reporter_desc": "VARCHAR(100)",
    "flow_code": "CHAR(1)", "flow_desc": "VARCHAR(20)",
    "partner_code": "INT", "partner_iso": "VARCHAR(5)", "partner_desc": "VARCHAR(100)",
    "partner2_code": "INT", "partner2_iso": "VARCHAR(5)", "partner2_desc": "VARCHAR(100)",
    "classification_code": "VARCHAR(5)", "classification_search_code": "VARCHAR(5)",
    "is_original_classification": "TINYINT(1)",
    "cmd_code": "VARCHAR(10)", "cmd_desc": "VARCHAR(500)",
    "aggr_level": "TINYINT", "is_leaf": "TINYINT(1)",
    "customs_code": "VARCHAR(10)", "customs_desc": "VARCHAR(100)",
    "mos_code": "INT", "mot_code": "INT", "mot_desc": "VARCHAR(50)",
    "qty_unit_code": "INT", "qty_unit_abbr": "VARCHAR(10)", "qty": "DOUBLE",
    "is_qty_estimated": "TINYINT(1)",
    "alt_qty_unit_code": "INT", "alt_qty_unit_abbr": "VARCHAR(10)", "alt_qty": "DOUBLE",
    "is_alt_qty_estimated": "TINYINT(1)",
    "net_wgt": "DOUBLE", "is_net_wgt_estimated": "TINYINT(1)",
    "gross_wgt": "DOUBLE", "is_gross_wgt_estimated": "TINYINT(1)",
    "cifvalue": "DOUBLE", "fobvalue": "DOUBLE", "primary_value": "DOUBLE",
    "legacy_estimation_flag": "TINYINT", "is_reported": "TINYINT(1)", "is_aggregate": "TINYINT(1)",
}

TABLES = {
    "faostat_palm_production": ("faostat", FAO_TYPES),
    "comtrade_trade_flows": ("comtrade", COMTRADE_TYPES),
}


def read_csv(path, types):
    df = pd.read_csv(path)
    df.columns = [snake(c) for c in df.columns]
    missing = set(df.columns) - set(types)
    if missing:
        raise SystemExit(f"Unmapped columns in {path}: {missing}")
    for col, typ in types.items():
        if typ == "TINYINT(1)" and col in df:
            df[col] = df[col].astype(int)
    return df[list(types.keys())].astype(object).where(df.notna(), None)


def create_table(cur, table, types):
    cols = ",\n  ".join(f"`{c}` {t} NULL" for c, t in types.items())
    cur.execute(f"DROP TABLE IF EXISTS `{table}`")
    cur.execute(
        f"CREATE TABLE `{table}` (\n  id INT AUTO_INCREMENT PRIMARY KEY,\n  {cols}\n) "
        "ENGINE=InnoDB DEFAULT CHARSET=utf8mb4"
    )


def main():
    for f in (COMTRADE_FILE, FAOSTAT_FILE):
        if not f.exists():
            raise SystemExit(f"File not found: {f}")

    conn = pymysql.connect(host=DB_HOST, port=DB_PORT, user=DB_USER,
                           password=DB_PASSWORD, charset="utf8mb4")
    cur = conn.cursor()
    cur.execute(f"CREATE DATABASE IF NOT EXISTS `{DB_NAME}` CHARACTER SET utf8mb4")
    cur.execute(f"USE `{DB_NAME}`")

    paths = {"faostat": FAOSTAT_FILE, "comtrade": COMTRADE_FILE}
    for table, (key, types) in TABLES.items():
        df = read_csv(paths[key], types)
        create_table(cur, table, types)
        cols = ", ".join(f"`{c}`" for c in df.columns)
        sql = f"INSERT INTO `{table}` ({cols}) VALUES ({', '.join(['%s'] * len(df.columns))})"
        cur.executemany(sql, df.values.tolist())
        print(f"{table}: inserted {len(df)} rows")

    conn.commit()
    conn.close()


if __name__ == "__main__":
    main()