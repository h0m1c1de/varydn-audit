require "yaml"

module Varydn
  module Audit
    # Which compliance controls each rule is relevant to, from
    # data/controls.yml. References are IDs with our own short titles: a
    # mapping says a finding bears on a control, never that the control is met.
    class ControlMapping
      PATH = File.expand_path("../../../data/controls.yml", __dir__)

      Control = Data.define(:framework, :framework_name, :id, :title) do
        def as_json
          { "framework" => framework, "id" => id, "title" => title }
        end
      end

      def self.default = @default ||= new(YAML.safe_load_file(PATH, aliases: false))

      attr_reader :controls, :unmapped

      def initialize(document)
        @controls = read_controls(document.fetch("frameworks")).freeze
        @rules = read_rules(document.fetch("rules")).freeze
        @unmapped = read_unmapped(document.fetch("unmapped")).freeze
      end

      def rule_ids
        @rules.keys
      end

      # The controls a rule is relevant to, in file order. Empty for a rule
      # that is unmapped or unknown.
      def for(rule_id)
        @rules.fetch(rule_id, [])
      end

      def accounted_for?(rule_id)
        @rules.key?(rule_id) || @unmapped.include?(rule_id)
      end

      private

      # Rules name a control by its ID alone, so an ID must be unique across
      # frameworks.
      def read_controls(frameworks)
        controls = frameworks.flat_map { |framework, definition| framework_controls(framework, definition) }
        duplicates = controls.map(&:id).tally.select { |_id, count| count > 1 }.keys
        refuse("defines #{duplicates.join(", ")} more than once") if duplicates.any?

        controls.to_h { |control| [ control.id, control ] }
      end

      def framework_controls(framework, definition)
        definition.fetch("controls").map do |id, title|
          Control.new(framework:, framework_name: definition.fetch("name"), id: id.to_s, title:)
        end
      end

      def read_rules(rules)
        rules.to_h do |rule_id, ids|
          unknown = ids - @controls.keys
          refuse("maps #{rule_id} to unknown controls #{unknown.join(", ")}") if unknown.any?

          [ rule_id, ids.map { |id| @controls.fetch(id) }.freeze ]
        end
      end

      def read_unmapped(rule_ids)
        unmapped = rule_ids.to_set
        both = unmapped & @rules.keys
        refuse("maps and unmaps #{both.to_a.sort.join(", ")}") if both.any?

        unmapped
      end

      def refuse(problem)
        raise Error, "controls.yml #{problem}"
      end
    end
  end
end
