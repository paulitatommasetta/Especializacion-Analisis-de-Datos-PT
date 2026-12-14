#Sprint 4 Consultas totales

#N1 1
SELECT *
FROM sprint3-analytics-paula-tommas.sprint3_silver.companies_clean c
INNER JOIN sprint3-analytics-paula-tommas.sprint3_silver.transactions_clean t 
USING (business_id)
WHERE DATE(t.timestamp) = "2022-03-12" AND c.country = "Germany";

#N1 2

CREATE OR REPLACE TABLE `sprint3-analytics-paula-tommas.sprint3_silver.transactions_recent` AS 
  SELECT * EXCEPT (timestamp),
    TIMESTAMP_SUB(
      CURRENT_TIMESTAMP(),
      INTERVAL CAST(RAND() * 50 AS INT64) DAY
    ) AS timestamp
  FROM `sprint3-analytics-paula-tommas.sprint3_silver.transactions_clean`;

CREATE OR REPLACE TABLE `sprint3-analytics-paula-tommas.sprint3_gold.fact_transactions_optimized` 
  PARTITION BY
    DATE(timestamp)
  CLUSTER BY business_id
  AS 
  SELECT * 
  FROM `sprint3-analytics-paula-tommas.sprint3_silver.transactions_recent`;

#N1 3

SELECT *
FROM `sprint3-analytics-paula-tommas.sprint3_silver.transactions_recent`
WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 720 HOUR);

SELECT *
FROM `sprint3-analytics-paula-tommas.sprint3_gold.fact_transactions_optimized`
WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 720 HOUR);

#N1 4

CREATE OR REPLACE MATERIALIZED VIEW `sprint3-analytics-paula-tommas.sprint3_gold.mv_daily_sales`
PARTITION BY DATE(fecha)
AS (
  SELECT 
    SUM(amount) AS ventas_diarias, 
    TIMESTAMP_TRUNC(timestamp, DAY) AS fecha
  FROM `sprint3-analytics-paula-tommas.sprint3_gold.fact_transactions_optimized`
  WHERE declined = 0
  GROUP BY fecha
);

SELECT * FROM `sprint3-analytics-paula-tommas.sprint3_gold.mv_daily_sales` 
ORDER BY fecha DESC;

#N2 1

WITH VIP_Stats AS (
  SELECT 
    user_id,
    ROUND(SUM(amount), 2) AS total_gastat,
    COUNT(transaction_id) AS num_compres,
    ROUND(AVG(amount), 2) AS tiquet_mig,
    MAX(amount) AS max_compra,
  FROM `sprint3-analytics-paula-tommas.sprint3_gold.fact_transactions_optimized`
  WHERE declined = 0
  GROUP BY user_id
  HAVING total_gastat > 500
)
SELECT u.user_id, CONCAT(u.name, ' ', u.surname) AS nom_complet, u.email, v.num_compres, v.tiquet_mig, v.max_compra, v.total_gastat
FROM VIP_Stats v
INNER JOIN `sprint3-analytics-paula-tommas.sprint3_silver.users_combined` u
USING (user_id)
ORDER BY v.total_gastat DESC;

#N2 2

SELECT 
  DATE(fecha) AS data,
  ventas_diarias AS Vendes_Avui,
  LAG(ventas_diarias) OVER (ORDER BY fecha) AS Vendes_Ahir,
  ROUND(((ventas_diarias - LAG(ventas_diarias) OVER (ORDER BY fecha))/ LAG(ventas_diarias) OVER (ORDER BY fecha)) * 100, 2) AS Diff_Percentual
FROM `sprint3-analytics-paula-tommas.sprint3_gold.mv_daily_sales`
ORDER BY fecha DESC;

#N2 3
SELECT 
  DATE(fecha) AS data,
  ROUND(ventas_diarias, 2) AS vendes_del_dia,
  ROUND(SUM(ventas_diarias) OVER (PARTITION BY EXTRACT(YEAR FROM fecha) ORDER BY fecha ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 2) AS vendes_acumulades_YTD
FROM `sprint3-analytics-paula-tommas.sprint3_gold.mv_daily_sales`
ORDER BY fecha DESC;

#N2 4

WITH tres_compres AS (
  SELECT 
    user_id,
    DATE(timestamp) AS data,
    amount,
    ROW_NUMBER() OVER(PARTITION BY user_id ORDER BY timestamp ASC) AS orden_compra
  FROM `sprint3-analytics-paula-tommas.sprint3_gold.fact_transactions_optimized` 
  WHERE declined = 0
  QUALIFY orden_compra <= 3
)

SELECT 
  u.user_id, 
  CONCAT(u.name, ' ', u.surname) AS nom_complet, 
  u.email,
  MAX(IF(tc.orden_compra = 3, tc.data, NULL)) AS data_tercera_compra,
  MAX(IF(tc.orden_compra = 3, tc.amount, NULL)) AS import_tercera_compra,
  ROUND(AVG(tc.amount), 2) AS mitjana_3_compras
FROM `sprint3-analytics-paula-tommas.sprint3_silver.users_combined` u
INNER JOIN tres_compres tc 
USING(user_id)
GROUP BY u.user_id, nom_complet, u.email
HAVING COUNT(tc.orden_compra) = 3;

#N3 1

CREATE OR REPLACE TABLE `sprint3-analytics-paula-tommas.sprint3_gold.product_dim_transactions_flat` AS
  SELECT
  t.transaction_id,
  t.timestamp,
  t.amount AS total_ticket_global,
  p.product_id AS product_sku,
  p.name AS product_name,
  p.price AS product_price
  FROM `sprint3-analytics-paula-tommas.sprint3_gold.fact_transactions_optimized` t
  CROSS JOIN UNNEST(t.product_ids) AS product_id
  LEFT JOIN `sprint3-analytics-paula-tommas.sprint3_gold.product_sales_ranking` p 
  ON SAFE_CAST(product_id AS INT64) = p.product_id
  WHERE t.declined = 0
  ORDER BY t.transaction_id;

#N3 2

WITH ranking_productos AS (
  SELECT
    product_sku,
    product_name,
    COUNT(product_sku) AS cant_vendida,
    DENSE_RANK() OVER (ORDER BY COUNT(product_sku) DESC) AS posicion
  FROM
    `sprint3-analytics-paula-tommas.sprint3_gold.product_dim_transactions_flat`
  GROUP BY
    product_sku,
    product_name
)
SELECT
  product_sku,
  product_name,
  cant_vendida,
  posicion
FROM
  ranking_productos
WHERE
  posicion <= 5
ORDER BY
  posicion;

#N3 3

CREATE OR REPLACE FUNCTION `sprint3-analytics-paula-tommas.sprint3_gold.calculate_tax`(price FLOAT64)
RETURNS FLOAT64
AS (
  ROUND((price * 1.21), 2)
);

CREATE OR REPLACE TABLE `sprint3-analytics-paula-tommas.sprint3_gold.product_dim_transactions_flat` AS
  SELECT
  t.transaction_id,
  t.timestamp,
  t.amount AS total_ticket_global,
  p.product_id AS product_sku,
  p.name AS product_name,
  p.price AS product_price,
  `sprint3-analytics-paula-tommas.sprint3_gold.calculate_tax`(price) AS product_price_tax_inc
  FROM `sprint3-analytics-paula-tommas.sprint3_gold.fact_transactions_optimized` t
  CROSS JOIN UNNEST(t.product_ids) AS product_id
  LEFT JOIN `sprint3-analytics-paula-tommas.sprint3_gold.product_sales_ranking` p 
  ON SAFE_CAST(product_id AS INT64) = p.product_id
  WHERE t.declined = 0
  ORDER BY t.transaction_id;
