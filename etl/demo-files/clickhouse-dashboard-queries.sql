-- Dashboard Grafana "Card fraud realtime" (8 panel dau): cung SQL voi panel, chay tay tren ClickHouse.
-- Nguon: repo ha tang terraform/modules/kafka/realtime/grafana/dashboards/card-fraud-realtime.json
-- $__timeFilter(...) cua Grafana da thay bang "3 gio gan nhat" (Last 3 hours tren dashboard).
-- Chay o: app > Du lieu > SQL > engine ClickHouse (nhom data-platform), hoac Grafana > Explore > clickhouse-rt.
-- FINAL: bang ReplacingMergeTree, gop ban ghi trung (lay lai offset Kafka) truoc khi dem.
-- Da chay thu 12-30 05:56 UTC: 192 canh bao / 1 gio, ~192.910 CZK, baseline 914 the den 2027-02-18.

-- 1. Giao dich / phut
SELECT count() AS giao_dich
FROM rt.card_events FINAL
WHERE event_ts BETWEEN now() - INTERVAL 1 MINUTE AND now();

-- 2. So tien 1 gio (CZK)
SELECT round(sum(amt)) AS czk
FROM rt.card_events FINAL
WHERE event_ts BETWEEN now() - INTERVAL 1 HOUR AND now();

-- 3. Canh bao 1 gio
SELECT count() AS canh_bao
FROM rt.card_alerts FINAL
WHERE alert_ts BETWEEN now() - INTERVAL 1 HOUR AND now();

-- 4. The nguy co cao (2 gio): view rt.v_card_risk gom canh bao 2 gio gan nhat theo the
SELECT countIf(risk_level IN ('critical', 'high')) AS the
FROM rt.v_card_risk;

-- 5. Tin cuoi tu Kafka: so giay tu lan nhan cuoi, do lech dong ho su kien so voi may
SELECT sec_since_last_ingest AS nhan_cach_day, event_clock_ahead_sec AS dong_ho_lech
FROM rt.v_pipeline_health;

-- 6. Baseline Gold: so the co baseline hanh vi (tu tang gold) va ngay du lieu cua baseline
SELECT baseline_cards AS the_co_baseline, toString(baseline_as_of) AS den_ngay
FROM rt.v_pipeline_health;

-- 7. Giao dich va so tien theo phut (3 gio)
SELECT toStartOfMinute(event_ts) AS time, count() AS giao_dich, round(sum(amt), 2) AS so_tien_czk
FROM rt.card_events FINAL
WHERE event_ts >= now() - INTERVAL 3 HOUR
GROUP BY time
ORDER BY time;

-- 8. Canh bao theo rule, moi 5 phut (3 gio)
SELECT toStartOfFiveMinutes(alert_ts) AS time, rule, count() AS canh_bao
FROM rt.card_alerts FINAL
WHERE alert_ts >= now() - INTERVAL 3 HOUR
GROUP BY time, rule
ORDER BY time, rule;

-- 8b. Cung so lieu, xoay ngang: moi rule mot cot (de doc / dan vao slide)
SELECT toStartOfFiveMinutes(alert_ts) AS time,
       countIf(rule = 'AMOUNT_SPIKE')    AS amount_spike,
       countIf(rule = 'NIGHT_HIGH_RISK') AS night_high_risk,
       countIf(rule = 'VELOCITY_2H')     AS velocity_2h,
       count()                           AS tong
FROM rt.card_alerts FINAL
WHERE alert_ts >= now() - INTERVAL 3 HOUR
GROUP BY time
ORDER BY time;
