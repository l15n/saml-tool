# Turns the attribute rows of a form into an attribute list. Each row has a
# name, newline-separated values, and an optional name format and xsi:type.
# Rows with a blank name are ignored.
module AttributeRows
  def self.from_params(rows)
    rows = rows.respond_to?(:values) ? rows.values : Array(rows)
    rows.filter_map do |row|
      row = row.respond_to?(:to_unsafe_h) ? row.to_unsafe_h : row.to_h
      name = row["name"].to_s.strip
      next if name.empty?

      entry = { "name" => name, "values" => row["values"].to_s.split(/\r?\n/).reject(&:empty?) }
      entry["name_format"] = row["name_format"].strip if row["name_format"].present?
      entry["xsi_type"] = row["xsi_type"].strip if row["xsi_type"].present?
      entry
    end
  end
end
