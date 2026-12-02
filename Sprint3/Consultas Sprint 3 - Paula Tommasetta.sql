#Códigos sql del sprint 3

#N1 - 1 database Silver
CREATE SCHEMA IF NOT EXISTS `sprint3-analytics-paula-tommas.sprint3_silver`
  OPTIONS (
    default_partition_expiration_days = 60,
    default_table_expiration_days = 60,
    description = 'silver',
    location = 'europe-southwest1',
    max_time_travel_hours = 168,
    storage_billing_model = LOGICAL);

#N1 - 2 tablas externas

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-paula-tommas.sprint3_bronze.transactions_raw`
  OPTIONS (
    format = 'CSV',
    uris = ['gs://bootcamp-data-analytics-public/ERP/transactions.csv'],
    field_delimiter = ';'
    );

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-paula-tommas.sprint3_bronze.companies_raw` 
(
  company_id STRING,
  company_name STRING,
  phone STRING,
  email STRING,
  country STRING,
  website STRING,
  merchant_category STRING,
  merchant_price_position STRING
) OPTIONS (
    format = 'CSV',
    uris = ['gs://bootcamp-data-analytics-public/ERP/companies.csv'],
    skip_leading_rows = 1,
    field_delimiter = ',',
    allow_jagged_rows = TRUE
    );

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-paula-tommas.sprint3_bronze.american_users_raw`
  OPTIONS (
    format = 'CSV',
    uris = ['gs://bootcamp-data-analytics-public/CRM/american_users.csv']
    );

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-paula-tommas.sprint3_bronze.european_users_raw`
  OPTIONS (
    format = 'CSV',
    uris = ['gs://bootcamp-data-analytics-public/CRM/european_users.csv']
    );

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-paula-tommas.sprint3_bronze.credit_cards_raw`
  OPTIONS (
    format = 'CSV',
    uris = ['gs://bootcamp-data-analytics-public/CRM/credit_cards.csv']
    );

#N1 - 4 

#4 A IA

CREATE OR REPLACE TABLE
  `sprint3-analytics-paula-tommas`.sprint3_bronze.transactions_raw_native AS
SELECT
  *
FROM
  `sprint3-analytics-paula-tommas`.sprint3_bronze.transactions_raw;

#4 B IA nativa vs externa

SELECT id
FROM `sprint3-analytics-paula-tommas.sprint3_bronze.transactions_raw_native`;

SELECT id
FROM `sprint3-analytics-paula-tommas.sprint3_bronze.transactions_raw`;

#4 C LIMIT

SELECT * FROM `sprint3-analytics-paula-tommas.sprint3_bronze.transactions_raw_native`;

SELECT * FROM `sprint3-analytics-paula-tommas.sprint3_bronze.transactions_raw_native`
LIMIT 10;

SELECT id FROM `sprint3-analytics-paula-tommas.sprint3_bronze.transactions_raw_native`;

SELECT * FROM `sprint3-analytics-paula-tommas.sprint3_bronze.transactions_raw`
LIMIT 10;

#N1 - 5 días con más ingresos

SELECT
  EXTRACT(DATE FROM timestamp) AS fecha,
  ROUND(SUM(amount), 2) AS ingresos
FROM `sprint3-analytics-paula-tommas.sprint3_bronze.transactions_raw_native`
WHERE timestamp >= TIMESTAMP('2021-01-01 00:00:00 UTC') 
  AND timestamp < TIMESTAMP('2022-01-01 00:00:00 UTC')
GROUP BY fecha
ORDER BY ingresos DESC
LIMIT 5;

#N1 - 6 CTE 

WITH transacciones_filt AS (
  SELECT 
    business_id,
    timestamp
  FROM `sprint3-analytics-paula-tommas.sprint3_bronze.transactions_raw_native`
  WHERE amount BETWEEN 100 AND 200
    AND DATE(timestamp) IN ("2015-04-29", "2018-07-20", "2024-03-13")
),
companias_uni AS (
  SELECT DISTINCT
    company_id,
    company_name,
    country
  FROM `sprint3-analytics-paula-tommas.sprint3_bronze.companies_raw`
)

SELECT 
  cu.company_name, 
  cu.country, 
  tf.timestamp 
FROM transacciones_filt tf
INNER JOIN companias_uni cu 
  ON tf.business_id = cu.company_id 
ORDER BY tf.timestamp DESC;

#N2 - 1 products silver

CREATE OR REPLACE TABLE `sprint3-analytics-paula-tommas.sprint3_silver.products_clean` AS 
 SELECT * EXCEPT (id,product_name, price, weight, warehouse_id),
    id AS product_id,
    product_name AS name,
    SAFE_CAST(price AS FLOAT64) AS price,
    SAFE_CAST(weight AS FLOAT64) AS weight,
    SAFE_CAST(REPLACE(warehouse_id, "WH-", "") AS INT64) AS warehourse_id
  FROM `sprint3-analytics-paula-tommas.sprint3_bronze.products_raw`;

#N2 - 2 transaction silver

CREATE OR REPLACE TABLE `sprint3-analytics-paula-tommas.sprint3_silver.transactions_clean` AS 
  SELECT * EXCEPT (id, timestamp, amount, product_ids, lat, longitude),
    id AS transaction_id,
    SAFE_CAST(timestamp AS TIMESTAMP) AS timestamp,
    SAFE_CAST(amount AS FLOAT64) AS amount,
    SPLIT(product_ids, ",") AS product_ids,
    SAFE_CAST(lat AS FLOAT64) AS lat,
    SAFE_CAST(longitude AS FLOAT64) AS longitude
  FROM `sprint3-analytics-paula-tommas.sprint3_bronze.transactions_raw`;

#N2 - 3 users silver

CREATE OR REPLACE TABLE `sprint3-analytics-paula-tommas.sprint3_silver.users_combined` AS
SELECT * EXCEPT (id),
  id AS user_id,
  "America" AS continent
FROM `sprint3-analytics-paula-tommas.sprint3_bronze.american_users_raw`
UNION ALL
SELECT * EXCEPT (id),
  id AS user_id,
  "Europe" AS continent
FROM `sprint3-analytics-paula-tommas.sprint3_bronze.european_users_raw`

#N2 - 4

CREATE OR REPLACE TABLE `sprint3-analytics-paula-tommas.sprint3_silver.companies_clean` AS 
 SELECT * EXCEPT (company_id),
 company_id AS business_id
FROM `sprint3-analytics-paula-tommas.sprint3_bronze.companies_raw`;

CREATE OR REPLACE TABLE `sprint3-analytics-paula-tommas.sprint3_silver.credit_cards_clean` AS 
 SELECT * EXCEPT (id),
  id AS card_id
FROM `sprint3-analytics-paula-tommas.sprint3_bronze.credit_cards_raw`;

#N3 - 1 vista mkt

CREATE OR REPLACE VIEW `sprint3-analytics-paula-tommas.sprint3_gold.v_marketing_kpis` (company_name, phone, country, avg_amount, client_tier)AS (
  SELECT
  c.company_name,
  c.phone,
  c.country,
  ROUND(AVG(t.amount), 2),
  CASE WHEN AVG(t.amount) > 260 THEN "Premium"
  ELSE "Standard"
  END AS client_tier
  FROM sprint3-analytics-paula-tommas.sprint3_silver.transactions_clean t
  INNER JOIN sprint3-analytics-paula-tommas.sprint3_silver.companies_clean c
  ON t.business_id = c.business_id
  GROUP BY c.company_name, c.phone, c.country);

  SELECT * FROM `sprint3-analytics-paula-tommas.sprint3_gold.v_marketing_kpis`
  ORDER BY avg_amount DESC;

#N3 - 2 ranking

CREATE OR REPLACE TABLE `sprint3-analytics-paula-tommas.sprint3_gold.product_sales_ranking` AS
  SELECT
  p.product_id,
  p.name,
  p.price,
  p.colour,
  COUNT(t.products) AS total_sold
  FROM `sprint3-analytics-paula-tommas.sprint3_silver.products_clean` p
  LEFT JOIN (
    SELECT SAFE_CAST(products AS INT64) AS products
    FROM `sprint3-analytics-paula-tommas.sprint3_silver.transactions_clean` t , UNNEST(t.product_ids) AS products) t
  ON p.product_id = t.products
  GROUP BY p.product_id, p.name, p.price, p.colour;

#N3 - 3 descarga

SELECT * 
FROM `sprint3-analytics-paula-tommas.sprint3_gold.product_sales_ranking`
ORDER BY total_sold DESC;

