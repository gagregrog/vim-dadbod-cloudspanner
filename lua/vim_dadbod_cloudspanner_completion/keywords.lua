-- SQL keyword list returned in 'any'-position completion.
-- Includes Spanner-specific keywords (INTERLEAVE, STORING, etc).

return {
	"SELECT", "FROM", "WHERE", "AND", "OR", "NOT", "IN", "EXISTS", "IS", "NULL",
	"LIKE", "BETWEEN", "GROUP", "BY", "ORDER", "ASC", "DESC", "HAVING", "LIMIT",
	"OFFSET", "JOIN", "LEFT", "RIGHT", "INNER", "OUTER", "FULL", "CROSS", "ON",
	"AS", "DISTINCT", "INSERT", "INTO", "VALUES", "UPDATE", "SET", "DELETE",
	"CREATE", "TABLE", "DROP", "ALTER", "INDEX", "VIEW", "UNION", "ALL",
	"CASE", "WHEN", "THEN", "ELSE", "END",
	"COUNT", "SUM", "AVG", "MIN", "MAX", "ARRAY", "ARRAY_AGG", "STRUCT",
	"WITH", "RECURSIVE",
	-- Spanner-specific
	"INTERLEAVE", "PARENT", "STORING", "OPTIONS", "PRIMARY", "KEY", "FOREIGN",
	"REFERENCES", "DEFAULT", "GENERATED", "ALWAYS",
}
