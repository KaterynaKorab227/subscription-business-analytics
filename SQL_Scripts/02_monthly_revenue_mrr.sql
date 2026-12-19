
-- ============================================
-- ЗАВДАННЯ 2. Дохід по місяцях
-- ============================================

-- 2.1. Розрахунок фактичного чистого доходу по місяцях

SELECT DATE_FORMAT(date, '%Y-%m') AS month,
       SUM(amount_usd) AS net_revenue
FROM transactions
GROUP BY month
ORDER BY month ASC;


-- 2.2. Досліджуємо тарифні плани, їх тривалість та базову вартість

SELECT *
FROM subscription_plans;


-- 2.3. Досліджуємо фінансові характеристики транзакцій
-- у розрізі тарифних планів та типів операцій

SELECT t.plan_id,
       s.plan_name,
       t.transaction_type,
       s.list_price_usd,
       COUNT(t.transaction_id) AS transaction_count,
       MIN(t.amount_usd) AS min_amount,
       MAX(t.amount_usd) AS max_amount,
       ROUND(AVG(t.amount_usd), 2) AS avg_amount,
       SUM(t.amount_usd) AS total_amount
FROM transactions t LEFT JOIN subscription_plans s ON t.plan_id = s.plan_id
GROUP BY t.plan_id, s.plan_name, t.transaction_type, s.list_price_usd
ORDER BY t.plan_id, t.transaction_type;


-- 2.4. Перевіряємо наявність повторних транзакцій типу first_payment у користувачів

SELECT user_id,
       COUNT(transaction_id) AS first_payment_count
FROM transactions
WHERE transaction_type = 'first_payment'
GROUP BY user_id
HAVING first_payment_count > 1;

-- Результат перевірки:
-- 223 користувачі мають більше однієї транзакції first_payment.
-- Причини повторних оплат потребують додаткового дослідження.


-- 2.5. Досліджуємо хронологію транзакцій користувачів із повторними first_payment

WITH repeated_payments AS (
    SELECT user_id,
           COUNT(transaction_id) AS first_payment_count
    FROM transactions
    WHERE transaction_type = 'first_payment'
    GROUP BY user_id
    HAVING first_payment_count > 1)
SELECT t.user_id, t.transaction_id, t.date, t.plan_id, t.transaction_type, t.amount_usd, t.campaign
FROM repeated_payments f JOIN transactions t ON f.user_id = t.user_id
ORDER BY t.user_id, t.date, t.transaction_id;

-- Виявлено сценарій повторної активації підписки після повернення коштів
-- через кампанію Win-back.
-- Повторні first_payment не видаляємо автоматично,
-- оскільки вони можуть відображати реальні події.


-- 2.6. Формуємо періоди активності підписок

SELECT t.user_id,
       t.transaction_id,
       t.plan_id,
       t.transaction_type,
       t.date AS start_date,
       s.duration_days,
       CASE WHEN t.transaction_type <> 'refund' THEN DATE_ADD(t.date, INTERVAL s.duration_days DAY) END AS end_date,
       t.amount_usd
FROM transactions t LEFT JOIN subscription_plans s ON t.plan_id = s.plan_id
WHERE t.transaction_type IN ('first_payment', 'renewal', 'upgrade', 'refund')
ORDER BY t.user_id, t.date, t.transaction_id;


-- 2.7. Визначаємо наступну транзакцію користувача за допомогою віконної функції LEAD()
-- для подальшого коригування періодів активності підписок

SELECT t.user_id,
       t.transaction_id,
       t.plan_id,
       t.transaction_type,
       t.date AS start_date,
       s.duration_days,
       CASE WHEN t.transaction_type <> 'refund' THEN DATE_ADD(t.date, INTERVAL s.duration_days DAY) END AS end_date,
       t.amount_usd,
       LEAD(t.date) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_transaction_date,
       LEAD(t.transaction_type) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_transaction_type,
       LEAD(t.plan_id) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_plan_id
FROM transactions t LEFT JOIN subscription_plans s ON t.plan_id = s.plan_id
WHERE t.transaction_type IN ('first_payment', 'renewal', 'upgrade', 'refund')
ORDER BY t.user_id, t.date, t.transaction_id;


-- 2.8. Коригуємо періоди активності підписок з урахуванням наступних фінансових операцій

WITH subscription_periods AS (
    SELECT t.user_id,
           t.transaction_id,
           t.plan_id,
           t.transaction_type,
           t.date AS start_date,
           s.duration_days,
           CASE WHEN t.transaction_type <> 'refund' THEN DATE_ADD(t.date, INTERVAL s.duration_days DAY) END AS end_date,
           t.amount_usd,
           LEAD(t.date) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_transaction_date,
           LEAD(t.transaction_type) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_transaction_type,
           LEAD(t.plan_id) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_plan_id
    FROM transactions t LEFT JOIN subscription_plans s ON t.plan_id = s.plan_id
    WHERE t.transaction_type IN ('first_payment', 'renewal', 'upgrade', 'refund'))
SELECT *,
       CASE WHEN end_date IS NULL THEN NULL
            WHEN next_transaction_date IS NULL THEN end_date
            WHEN next_transaction_date < end_date THEN next_transaction_date
            ELSE end_date END AS effective_end_date
FROM subscription_periods
ORDER BY user_id, start_date, transaction_id;


-- 2.9. Нормалізуємо фактичну вартість підписок до місячного еквівалента
-- для розрахунку MRR

WITH subscription_periods AS (
    SELECT t.user_id,
           t.transaction_id,
           t.plan_id,
           t.transaction_type,
           t.date AS start_date,
           s.duration_days,
           CASE WHEN t.transaction_type <> 'refund' THEN DATE_ADD(t.date, INTERVAL s.duration_days DAY) END AS end_date,
           t.amount_usd,
           LEAD(t.date) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_transaction_date,
           LEAD(t.transaction_type) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_transaction_type,
           LEAD(t.plan_id) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_plan_id
    FROM transactions t LEFT JOIN subscription_plans s ON t.plan_id = s.plan_id
    WHERE t.transaction_type IN ('first_payment', 'renewal', 'upgrade', 'refund'))
SELECT *,
       CASE WHEN end_date IS NULL THEN NULL
            WHEN next_transaction_date IS NULL THEN end_date
            WHEN next_transaction_date < end_date THEN next_transaction_date
            ELSE end_date END AS effective_end_date,
       CASE WHEN transaction_type = 'refund' THEN 0
            WHEN plan_id = 'P02' THEN amount_usd
            WHEN plan_id = 'P03' THEN amount_usd / 3
            WHEN plan_id = 'P04' THEN amount_usd / 12
            ELSE 0 END AS monthly_recurring_amount
FROM subscription_periods
ORDER BY user_id, start_date, transaction_id;


-- 2.10. Формуємо календар місяців за весь період дослідження

WITH RECURSIVE calendar AS (
    SELECT CAST(DATE_FORMAT(MIN(date), '%Y-%m-01') AS DATE) AS month_start
    FROM transactions
    UNION ALL
    SELECT DATE_ADD(month_start, INTERVAL 1 MONTH)
    FROM calendar
    WHERE month_start < (
        SELECT CAST(DATE_FORMAT(MAX(date), '%Y-%m-01') AS DATE)
        FROM transactions))
SELECT month_start,
       LAST_DAY(month_start) AS month_end
FROM calendar
ORDER BY month_start;


-- 2.11. Розраховуємо MRR та кількість активних регулярних підписок
-- на кінець кожного місяця

WITH RECURSIVE calendar AS (
    SELECT CAST(DATE_FORMAT(MIN(date), '%Y-%m-01') AS DATE) AS month_start
    FROM transactions
    UNION ALL
    SELECT DATE_ADD(month_start, INTERVAL 1 MONTH)
    FROM calendar
    WHERE month_start < (
        SELECT CAST(DATE_FORMAT(MAX(date), '%Y-%m-01') AS DATE)
        FROM transactions)),
subscription_periods AS (
    SELECT t.user_id,
           t.transaction_id,
           t.plan_id,
           t.transaction_type,
           t.date AS start_date,
           s.duration_days,
           CASE WHEN t.transaction_type <> 'refund' THEN DATE_ADD(t.date, INTERVAL s.duration_days DAY) END AS end_date,
           t.amount_usd,
           LEAD(t.date) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_transaction_date
    FROM transactions t LEFT JOIN subscription_plans s ON t.plan_id = s.plan_id
    WHERE t.transaction_type IN ('first_payment', 'renewal', 'upgrade', 'refund')),
active_periods AS (
    SELECT *,
           CASE WHEN end_date IS NULL THEN NULL
                WHEN next_transaction_date IS NULL THEN end_date
                WHEN next_transaction_date < end_date THEN next_transaction_date
                ELSE end_date END AS effective_end_date,
           CASE WHEN transaction_type = 'refund' THEN 0
                WHEN plan_id = 'P02' THEN amount_usd
                WHEN plan_id = 'P03' THEN amount_usd / 3
                WHEN plan_id = 'P04' THEN amount_usd / 12
                ELSE 0 END AS monthly_recurring_amount
    FROM subscription_periods)
SELECT DATE_FORMAT(c.month_start, '%Y-%m') AS month,
       COUNT(DISTINCT a.user_id) AS active_users,
       ROUND(COALESCE(SUM(a.monthly_recurring_amount), 0), 2) AS mrr
FROM calendar c
LEFT JOIN active_periods a ON a.start_date < DATE_ADD(c.month_start, INTERVAL 1 MONTH)
    AND a.effective_end_date >= DATE_ADD(c.month_start, INTERVAL 1 MONTH)
    AND a.monthly_recurring_amount > 0
GROUP BY c.month_start
ORDER BY c.month_start;


-- 2.12. Перевіряємо період доступних транзакцій

SELECT MIN(date) AS min_date,
       MAX(date) AS max_date
FROM transactions;

-- Результат перевірки:
-- Початок періоду: 2024-02-01 07:52:38.
-- Кінець періоду: 2025-08-30 23:46:59.
-- Серпень 2025 року потенційно є неповним місяцем,
-- що необхідно враховувати при інтерпретації результатів.


-- 2.13. Фінальний датасет для аналізу щомісячного доходу та MRR

WITH RECURSIVE calendar AS (
    SELECT CAST(DATE_FORMAT(MIN(date), '%Y-%m-01') AS DATE) AS month_start
    FROM transactions
    UNION ALL
    SELECT DATE_ADD(month_start, INTERVAL 1 MONTH)
    FROM calendar
    WHERE month_start < (
        SELECT CAST(DATE_FORMAT(MAX(date), '%Y-%m-01') AS DATE)
        FROM transactions)),
subscription_periods AS (
    SELECT t.user_id,
           t.transaction_id,
           t.plan_id,
           t.transaction_type,
           t.date AS start_date,
           s.duration_days,
           CASE WHEN t.transaction_type <> 'refund' THEN DATE_ADD(t.date, INTERVAL s.duration_days DAY) END AS end_date,
           t.amount_usd,
           LEAD(t.date) OVER (PARTITION BY t.user_id ORDER BY t.date, t.transaction_id) AS next_transaction_date
    FROM transactions t LEFT JOIN subscription_plans s ON t.plan_id = s.plan_id
    WHERE t.transaction_type IN ('first_payment', 'renewal', 'upgrade', 'refund')),
active_periods AS (
    SELECT *,
           CASE WHEN end_date IS NULL THEN NULL
                WHEN next_transaction_date IS NULL THEN end_date
                WHEN next_transaction_date < end_date THEN next_transaction_date
                ELSE end_date END AS effective_end_date,
           CASE WHEN transaction_type = 'refund' THEN 0
                WHEN plan_id = 'P02' THEN amount_usd
                WHEN plan_id = 'P03' THEN amount_usd / 3
                WHEN plan_id = 'P04' THEN amount_usd / 12
                ELSE 0 END AS monthly_recurring_amount
    FROM subscription_periods),
monthly_revenue AS (
    SELECT DATE_FORMAT(date, '%Y-%m') AS month,
           SUM(amount_usd) AS net_revenue
    FROM transactions
    GROUP BY month)
SELECT DATE_FORMAT(c.month_start, '%Y-%m') AS month,
       COALESCE(MAX(r.net_revenue), 0) AS net_revenue,
       COUNT(DISTINCT a.user_id) AS active_users,
       ROUND(COALESCE(SUM(a.monthly_recurring_amount), 0), 2) AS mrr
FROM calendar c
LEFT JOIN active_periods a ON a.start_date < DATE_ADD(c.month_start, INTERVAL 1 MONTH)
    AND a.effective_end_date >= DATE_ADD(c.month_start, INTERVAL 1 MONTH)
    AND a.monthly_recurring_amount > 0
LEFT JOIN monthly_revenue r ON DATE_FORMAT(c.month_start, '%Y-%m') = r.month
GROUP BY c.month_start
ORDER BY c.month_start;


-- ОСОБЛИВОСТІ ТА ОБМЕЖЕННЯ РОЗРАХУНКУ MRR

-- MRR розраховано на основі доступної історії транзакцій,
-- оскільки окрема таблиця статусів підписок відсутня.
--
-- Для нормалізації вартості використовуємо:
-- P02 (Monthly) — фактична вартість оплати;
-- P03 (Quarterly) — фактична вартість оплати / 3;
-- P04 (Annual) — фактична вартість оплати / 12.
--
-- Lifetime, Trial та Refund не формують регулярного доходу.
-- Повернення коштів припиняє попередній період активності.
-- При достроковому продовженні або зміні тарифного плану
-- попередній період завершується датою наступної транзакції.
-- Невикористані дні попередньої підписки не переносяться.
--
-- Net Revenue відображає фактичні фінансові транзакції,
-- тоді як MRR характеризує місячний еквівалент доходу
-- від активних регулярних підписок.
--
-- Отриманий фінальний датасет використовується
-- для подальшого аналізу в Google Sheets.