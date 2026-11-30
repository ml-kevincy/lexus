-- 3 進到車款頁的方式：看過車款頁的工作階段，第一頁（落地頁）是車款頁、首頁，還是其他頁
-- 落地頁用 GA4 在每個工作階段第一個 page_view 標記的 entrances = 1，不靠事件時間排序（同一批事件時間戳記相同）。
-- 沒有 entrances = 1 的工作階段（前一天開始、跨日延續）排除，避免把中途頁誤當落地頁。
WITH base AS ({BASE}),
land AS (
  SELECT sess, ANY_VALUE(dev) AS dev, ARRAY_AGG(path ORDER BY ts LIMIT 1)[OFFSET(0)] AS lpath
  FROM base WHERE event_name = 'page_view' AND entrance = 1 GROUP BY sess
),
viewed AS (SELECT DISTINCT sess, page_model AS model FROM base WHERE event_name = 'page_view' AND page_model IS NOT NULL),
u AS (SELECT l.sess, l.dev, v.model, l.lpath FROM land l JOIN viewed v USING (sess))
-- 各車款（工作階段 × 車款）：落地頁就是該車款頁＝直接落地
SELECT d AS device, u.model AS model,
  CASE WHEN UPPER(REGEXP_EXTRACT(u.lpath, r'^/showroom/([^/?#]+)')) = u.model THEN 'direct'
       WHEN u.lpath IN ('/', '/index.aspx', '/index.html') THEN 'home' ELSE 'other' END AS cat,
  COUNT(*) AS n, CAST(NULL AS STRING) AS lpath
FROM u, UNNEST(['all', u.dev]) AS d GROUP BY 1, 2, 3
UNION ALL
-- 全部車款（以工作階段計，不重複）：落地頁是任一車款頁＝直接落地
SELECT d, 'all',
  CASE WHEN STARTS_WITH(lpath, '/showroom/') THEN 'direct'
       WHEN lpath IN ('/', '/index.aspx', '/index.html') THEN 'home' ELSE 'other' END,
  COUNT(*), CAST(NULL AS STRING)
FROM (SELECT DISTINCT sess, dev, lpath FROM u), UNNEST(['all', dev]) AS d GROUP BY 1, 2, 3
UNION ALL
-- 「其他頁」裡最常見的落地頁（全部車款、全部裝置），給報表說明用
SELECT 'all', 'all', 'other_path', COUNT(*), REGEXP_EXTRACT(lpath, r'^(/[^/?#]*(?:/[^/?#]*)?)') AS lpath
FROM (SELECT DISTINCT sess, lpath FROM u)
WHERE NOT STARTS_WITH(lpath, '/showroom/') AND lpath NOT IN ('/', '/index.aspx', '/index.html')
GROUP BY 5
