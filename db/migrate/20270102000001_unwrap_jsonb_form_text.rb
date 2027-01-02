class UnwrapJsonbFormText < ActiveRecord::Migration[8.0]
  # The jsonb columns edited through a form's JSON editor. Each held the
  # submitted JSON text as a JSON string, wrapped once more on every save.
  COLUMNS = {
    "cable_types" => %w[environment_protection applicable_standard],
    "electrical_equipment" => %w[additional_data],
    "instrument_pressure_gauges" => %w[accessories],
    "instrument_temperature_gauges" => %w[accessories],
    "instrument_pressure_transmitters" => %w[accessories],
  }.freeze

  # Each string value is parsed until it's no longer a string. An object or
  # array replaces the string; anything else is left as it is and listed,
  # to be corrected by hand.
  def up
    COLUMNS.each do |table, columns|
      columns.each do |column|
        rows = select_rows("SELECT id, #{column} #>> '{}' FROM #{table} WHERE jsonb_typeof(#{column}) = 'string'")
        rows.each do |id, text|
          value = unwrap(text)
          if value.is_a?(Hash) || value.is_a?(Array)
            execute("UPDATE #{table} SET #{column} = #{quote(value.to_json)}::jsonb WHERE id = #{Integer(id)}")
          else
            say "#{table}.#{column} id #{id} is not a JSON object or array, left as it is: #{text}"
          end
        end
      end
    end
  end

  # Nothing to undo - the strings were never the intended values.
  def down
  end

  private

    def unwrap(text)
      value = text
      value = JSON.parse(value) while value.is_a?(String)
      value
    rescue JSON::ParserError
      value
    end
end
