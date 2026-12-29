# Bill of materials explosion

Trace each saleable silicon product (FIN) through its production stages to the components used at each stage. The project implements the same annual report in two ways.

| Implementation | Entry point | Output |
| --- | --- | --- |
| Python and pandas | [Jupyter notebook](bom_explosion.ipynb) | Excel workbook with the hierarchy and annual source edges |
| PostgreSQL | [SQL script](bom_explosion.sql) | Recursive view named **bom_explosion** |

Each row connects a FIN product to one production material and one direct component. A manufactured component (PROD) can have its own components. Additives (ADD) and raw materials (RM) end a branch.

~~~text
FIN A
└── PROD B
    ├── PROD C
    │   └── RM D
    └── ADD E
~~~

For this example the report contains three relationships.

| fin_material_id | prod_material_id | component_id |
| --- | --- | --- |
| A | B | C |
| A | B | E |
| A | C | D |

The letters are illustrative. Both implementations expect numeric material IDs.

## Input

Place **task_2_data_ex.xlsx** in the repository root next to the notebook. The workbook and generated reports are excluded from Git. Use the first worksheet with these columns in the order shown for the SQL import.

~~~text
year, month, produced_material, produced_material_production_type,
produced_material_release_type, produced_material_quantity,
component_material, component_material_production_type,
component_material_release_type, component_material_quantity, plant_id
~~~

The requested reporting years are 2024 and 2025. The original workbook contains 2024 only. To include 2025, supply the additional monthly rows in the same format. Both implementations process all years present in the input.

## Run the notebook

Use Python 3.10 or later. From the repository root, create a virtual environment and activate it.

~~~powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
~~~

On macOS or Linux, activate with `source .venv/bin/activate`. Then run the following commands.

~~~sh
python -m pip install -r requirements.txt
python -m jupyter lab bom_explosion.ipynb
~~~

Choose **Run → Run All Cells**. The notebook writes **bom_explosion_result.xlsx** in the same directory. The **bom_explosion** sheet contains the report and **annual_bom_edges** contains the grouped source records. Running the notebook again replaces this workbook.

## Run PostgreSQL

Use a fresh database and the psql client. The SQL script creates an empty source table and a view. Loading the data is a separate step.

1. Export the first worksheet to **bom_source.csv** in the repository root. For a UTF-8 CSV with a header, comma separators and integer IDs, run this command in the Python environment above.

   ~~~sh
   python -c "import pandas as pd; df = pd.read_excel('task_2_data_ex.xlsx', dtype={'plant_id': str}); df.dropna(how='all').convert_dtypes().to_csv('bom_source.csv', index=False)"
   ~~~

2. Open psql from the repository root, connected to the empty database. Run these commands in psql. Import the source once to avoid double counting.

   ~~~sql
   \set ON_ERROR_STOP on
   \i bom_explosion.sql
   \copy bom_source FROM 'bom_source.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
   SELECT year, plant, count(DISTINCT fin_material_id) AS fin_count, count(*) AS rows
   FROM bom_explosion
   GROUP BY year, plant
   ORDER BY year, plant;
   \copy (SELECT * FROM bom_explosion ORDER BY year, plant, fin_material_id, prod_material_id, component_id) TO 'bom_explosion_result.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
   ~~~

The view reads **bom_source** on each query. The last command saves a local CSV.

## Report structure

| Group | Columns in output order |
| --- | --- |
| Plant | `plant` |
| Saleable product | `fin_material_id`, `fin_material_release_type`, `fin_material_production_type`, `fin_production_quantity` |
| Production material | `prod_material_id`, `prod_material_release_type`, `prod_material_production_type`, `prod_material_production_quantity` |
| Component | `component_id`, `component_material_release_type`, `component_material_production_type`, `component_consumption_quantity` |
| Period | `year` |

## Interpretation and limits

- Monthly quantities are summed for each material–component relationship within a plant and year, keeping material types separate.
- A FIN → PROD link identifies the first production material. The output starts with that material's direct components. FIN links to other release types are skipped.
- Quantities describe annual source relationships. They are not prorated across FIN products. Production quantities can repeat across components, so summing the report's production columns can overstate output.
- A shared subassembly can appear along several paths. The notebook raises an error on a cycle. The SQL view stops following a branch when a production material repeats.
