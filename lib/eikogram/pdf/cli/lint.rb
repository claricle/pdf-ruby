# frozen_string_literal: true

module Eikogram
  module Pdf
    class CLI
      module Lint
        Profile = Struct.new(:key, :rules) do
          def name
            "#{key} (#{rules.name})"
          end

          def validate(document)
            rules.validate(document)
          end
        end
        private_constant :Profile

        module_function

        def call(file, profile:, format:)
          selected = resolve_profile(profile) if profile
          lens = Lens.new(profile: selected)
          renderer = renderer_for(format)
          report = File.open(file, "rb") { |input| validate(lens, input, selected) }
          print renderer.render(report)
          report.valid
        rescue SystemCallError, LoadError => e
          abort "Error: #{e.message}"
        end

        def resolve_profile(key)
          profiles = Conformance::PdfA.profiles.merge(
            Conformance::PdfX.profiles, Conformance::PdfVT::LEVEL_RULESETS,
            ua: Conformance::PdfUA::RULESET
          )
          rules = profiles.fetch(key.downcase.to_sym) do
            abort "Unknown profile #{key.inspect}. Valid keys: #{profiles.keys.join(', ')}"
          end
          Profile.new(key, rules)
        end

        def renderer_for(format)
          case format
          when "json" then LensCore::Renderers::Json
          when "yaml" then LensCore::Renderers::Yaml
          when "human" then LensCore::Renderers::Human
          else abort "Unknown format #{format.inspect}. Valid formats: json, yaml, human"
          end
        end

        def validate(lens, input, profile)
          lens.validate(input)
        rescue StandardError, SystemStackError => e
          # Malformed input can also cause errors outside Eikogram::Pdf's error hierarchy.
          LensCore::Report.new(
            producer: LensCore::Producer.new(name: "eikogram-pdf", version: Eikogram::Pdf::VERSION),
            profile: LensCore::Profile.new(id: profile ? profile.name : "PDF"),
            valid: false, diagnostics: [
              LensCore::Diagnostic.new(
                severity: "error", kind: "pdf.validation", requirement_id: "pdf.validation",
                message: "Could not validate PDF: #{e.message}".encode("UTF-8", invalid: :replace, undef: :replace)
              ),
            ]
          )
        end
      end
    end
  end
end
