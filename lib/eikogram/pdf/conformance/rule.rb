# frozen_string_literal: true

module Eikogram
  module Pdf
    module Conformance
      # A single validation check. Each rule is self-contained: given a
      # document, it returns zero or more Violations. Rules are
      # registered into a RuleSet; adding a new check = defining a new
      # Rule + registering it (no switch to edit — OCP).
      Rule = Struct.new(:id, :description, :severity, :spec_clause, :check, keyword_init: true) do
        def evaluate(document)
          result = check.call(document)
          return [] unless result

          result.is_a?(::Array) ? result : [result]
        end
      end

      # A rule violation found during validation.
      Violation = Struct.new(:rule_id, :message, :object, :severity, :spec_clause,
                             keyword_init: true) do
        def error? = severity == :error
        def warning? = severity == :warning
      end

      # Aggregated validation output. Knows whether the document
      # passes (no errors) and can filter by severity.
      ValidationResult = Struct.new(:profile, :violations, keyword_init: true) do
        def passed? = errors.empty?

        def errors = violations.select(&:error?)

        def warnings = violations.select(&:warning?)

        def infos = violations.reject { |v| v.error? || v.warning? }

        def violation_count = violations.length
      end

      # A named collection of rules. Rules are added via #register
      # and evaluated via #validate. Open for extension (new rules =
      # register, no code edits), closed for modification.
      #
      # A built-in profile is GLOBAL READ-ONLY: `build` registers its rules
      # once, while the library loads in the main Ractor, then deep-freezes
      # the rule set with `Ractor.make_shareable`, so every Ractor validates
      # against the same immutable table (an unshareable constant raises
      # Ractor::IsolationError in a worker Ractor). A profile an application
      # composes itself stays mutable: that is `RuleSet.new` + #register.
      class RuleSet
        attr_reader :name, :rules

        def initialize(name)
          @name = name
          @rules = []
        end

        # Build the GLOBAL READ-ONLY rule set +name+: the block registers
        # the rules, then the result is made shareable.
        def self.build(name)
          ruleset = new(name)
          yield ruleset
          Ractor.make_shareable(ruleset)
        end

        def register(rule)
          @rules << rule
          self
        end

        def validate(document)
          violations = @rules.flat_map do |rule|
            rule.evaluate(document).map do |v|
              ensure_violation(v, rule)
            end
          end
          ValidationResult.new(profile: @name, violations: violations)
        end

        private

        def ensure_violation(value, rule)
          return value if value.is_a?(Violation)

          Violation.new(
            rule_id: rule.id,
            message: value.to_s,
            severity: rule.severity,
            spec_clause: rule.spec_clause
          )
        end
      end
    end
  end
end
