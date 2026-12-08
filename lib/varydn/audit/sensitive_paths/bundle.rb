require "bundler"

module Varydn
  module Audit
    class SensitivePaths
      # The gems each committed lockfile holds, read with Bundler's own parser.
      class Bundle
        LOCKFILES = %w[Gemfile.lock gems.locked].freeze

        Lock = Data.define(:path, :versions)

        attr_reader :locks, :problems

        def self.lockfile?(path) = LOCKFILES.include?(File.basename(path))

        def initialize(repository)
          @problems = []
          @locks = repository.files.select { |file| self.class.lockfile?(file.path) }
                             .filter_map { |file| parse(file) }.freeze
          @problems.freeze
        end

        # With no lockfile nothing can be ruled out, so every gem's rules apply.
        def locked?(name) = locks.empty? || locks.any? { |lock| lock.versions.key?(name) }

        private

        def parse(file)
          # Bundler prints deprecations for malformed lockfiles through its UI.
          lockfile = Bundler.ui.silence { Bundler::LockfileParser.new(file.read) }
          Lock.new(path: file.path, versions: versions(lockfile))
        rescue Bundler::LockfileError => error
          @problems << Schema::Problem.new(path: file.path, message: error.message.lines.first.chomp)
          nil
        end

        def versions(lockfile) = lockfile.specs.to_h { |spec| [ spec.name, spec.version.to_s ] }.freeze
      end
    end
  end
end
