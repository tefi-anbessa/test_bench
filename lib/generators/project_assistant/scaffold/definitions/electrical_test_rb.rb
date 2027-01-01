# Ruby-format equivalent of electrical_test.yml and electrical_test.txt -
# same fields, same options, covering every field option. scaffold_generator_test
# checks all three process to identical fields. Named distinctly from
# electrical_test.yml (not electrical_test.rb) because
# ScaffoldHelper#load_definition prefers a .yml file over a .rb file of the
# same base name, so a same-named .rb file here would never actually load.
{
  name: { type: :string, required: true, index: true, label: true, valid: "Test_name" },
  description: { type: :text, valid: "Test" },
  selector: { type: :enum, keys: %w[a b c], valid: "a" },
  status: { type: :enum_translated, keys: %w[alpha bravo], valid: "bravo" },
  sort_order: { type: :integer, index: true, step: 10, min: 0, max: 1000, valid: 100, unique: true },
  power: { type: :float, precision: 5, units: "W", si: true, step: 0.1, min: -50.5, max: 100, valid: 2.2 },
  ratio: { type: :float, step: "any", valid: 0.5 },
  factor: { type: :float, valid: 1.5 },
  money: { type: :decimal, units: "$", precision: 7, scale: 2, step: 0.05, valid: 5555.55 },
  cost: { type: :decimal, precision: 9, scale: 3, valid: 1.234 },
  switch: { type: :boolean, valid: true },
  birthday: { type: :date },
  created: { type: :datetime },
  flex_field: { type: :jsonb },
  code: { type: :string, uniq: [:parent, :owner], valid: "AA" },
  shared_rating: { type: :enum_translated, shared: true, keys: %w[low high], valid: "low" },
  shared_note: { type: :string, shared: true },
  blob: { type: :binary },
  parent: { type: :references, required: false, unique: :owner },
  owner: { type: :belongs_to, required: true, unique: true },
  subject: { type: :references, polymorphic: true }
}
