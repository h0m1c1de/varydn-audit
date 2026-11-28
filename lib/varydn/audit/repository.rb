module Varydn
  module Audit
    # The files an assessment may read. In a git work tree that is the tracked
    # files, so ignored files such as `.env` are never opened while a committed
    # `settings.local.json` is still seen. Anywhere else it is a filesystem
    # walk. Either way, paths that resolve outside the root, binaries and
    # oversized files are excluded and counted by reason.
    class Repository
      # Larger than varydn_cipher's 2 MiB: structure.sql in a large Rails app
      # passes that, and dropping it would silently empty the sensitive path map.
      MAX_FILE_BYTES = 8 * 1024 * 1024
      BINARY_SNIFF_BYTES = 8_192

      # Ported from varydn_cipher/scanner.rs. Its file skip list is not ported:
      # it drops schema.rb, structure.sql and Gemfile.lock, which this tool reads.
      SKIPPED_DIRECTORIES = %w[
        .git .hg .svn node_modules target vendor tmp log coverage dist build .next .nuxt
        .venv venv __pycache__ .bundle .terraform .yarn bower_components
      ].freeze

      # Counts are entries: a pruned directory, or one git reports as wholly
      # ignored or untracked, counts once.
      SKIP_REASONS = %w[
        ignored untracked excluded_directory outside_root not_a_file binary oversized unreadable
      ].freeze

      SourceFile = Data.define(:path, :absolute_path) do
        def read
          File.binread(absolute_path).force_encoding(Encoding::UTF_8)
        end
      end

      attr_reader :root

      def initialize(root, max_file_bytes: MAX_FILE_BYTES)
        @root = Pathname(root).expand_path
        @max_file_bytes = max_file_bytes
      end

      def files
        inventory.fetch(:files)
      end

      def skipped
        inventory.fetch(:skipped)
      end

      def git?
        inventory.fetch(:git)
      end

      private

      def inventory
        @inventory ||= begin
          tally = Hash.new(0)
          real_root = @root.realpath
          git = GitIndex.new(@root).work_tree?
          files = candidate_paths(git, tally).filter_map { |path| admit(path, real_root, tally) }

          { git:, files: files.freeze, skipped: SKIP_REASONS.to_h { |reason| [ reason, tally[reason] ] }.freeze }
        end
      rescue SystemCallError => error
        raise Error, "could not read #{@root}: #{error.message}"
      end

      def candidate_paths(git, tally)
        (git ? tracked_paths(tally) : walked_paths(tally, @root)).uniq.sort
      end

      def tracked_paths(tally)
        index = GitIndex.new(@root)
        tally["untracked"] += index.untracked_count
        tally["ignored"] += index.ignored_count

        index.tracked.reject do |path|
          excluded = path.split("/")[0...-1].any? { |segment| SKIPPED_DIRECTORIES.include?(segment) }
          tally["excluded_directory"] += 1 if excluded
          excluded
        end
      end

      # Does not descend into symlinked directories, which may leave the root or
      # loop. Symlinked files are judged in #admit like any other path.
      def walked_paths(tally, directory, prefix = nil)
        Dir.children(directory).sort.flat_map do |name|
          path = prefix ? "#{prefix}/#{name}" : name
          absolute = directory.join(name)

          if !absolute.lstat.directory?
            [ path ]
          elsif SKIPPED_DIRECTORIES.include?(name)
            tally["excluded_directory"] += 1
            []
          else
            walked_paths(tally, absolute, path)
          end
        end
      rescue SystemCallError
        tally["unreadable"] += 1
        []
      end

      def admit(path, real_root, tally)
        real = @root.join(path).realpath
        reason = rejection(real, real_root)
        return SourceFile.new(path:, absolute_path: real.to_s) unless reason

        tally[reason] += 1
        nil
      rescue SystemCallError
        tally["unreadable"] += 1
        nil
      end

      def rejection(real, real_root)
        return "outside_root" unless real.ascend.include?(real_root)

        stat = real.stat
        return "not_a_file" unless stat.file?
        return "oversized" if stat.size > @max_file_bytes

        "binary" if File.open(real, "rb") { |file| file.read(BINARY_SNIFF_BYTES) }.to_s.include?("\0")
      end
    end
  end
end
