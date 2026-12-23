-- Specimens and their weights
CREATE TABLE specimen (
  id INTEGER PRIMARY KEY,
  name VARCHAR(80) NOT NULL,
  created_at TIMESTAMP DEFAULT now()
);

SELECT s.name, COUNT(w.id) AS weights
FROM specimen AS s
LEFT JOIN weight AS w ON w.specimen_id = s.id
WHERE s.name LIKE 'Red Hat%'
GROUP BY s.name
ORDER BY weights DESC
LIMIT 10;
