# ביקוש לאג"ח כשרות והשפעתו על תשואה

נתונים: קרנות (ריפו Funds, 2026-09), מסלולים (דוחות 2024Q1-2026Q3), כשרות מסלולים והת"ע (ריפו Revach).

| קובץ | תוכן |
|---|---|
| `bound_demand.csv` | ביקוש כפוף לכל רמת כשרות (קרנות + מסלולים ישיר + מסלולים דרך קרנות בלי הכשרות), בלי כפילות |
| `bound_by_instrument_class.csv` | הביקוש הכפוף לפי סוג נייר: מובנות/מסחרי, בנקים וביטוח, שאר הענפים |
| `per_bond.csv` | לכל אג"ח: ביקוש כולל וחלק כפוף לכל רמה |
| `bond_panel.csv`, `gov_panel.csv`, `spread_panel.csv` | פאנל תשואות רבעוני ומרווח מעל עקום ממשלתי |
| `spread_analysis.json` | כל תוצאות הרגרסיות (חתך, אירוע DiD, מינון-תגובה, חוסן) |

סקריפטים: `scripts/funds_holdings/kosher_bond_demand.py`, `bond_yield_panel.py`, `kosher_spread_analysis.py`.
