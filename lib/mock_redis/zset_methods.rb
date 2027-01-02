require 'mock_redis/assertions'
require 'mock_redis/utility_methods'
require 'mock_redis/zset'

class MockRedis
  module ZsetMethods
    include Assertions
    include UtilityMethods

    def zadd(key, *args)
      zadd_options = {}
      zadd_options = args.pop if args.last.is_a?(Hash)

      if zadd_options.include?(:nx) && zadd_options.include?(:xx)
        raise Error.command_error(
          'ERR XX and NX options at the same time are not compatible',
          self
        )
      end

      if zadd_options.include?(:gt) && zadd_options.include?(:nx)
        raise Error.command_error(
          'ERR GT, LT, and/or NX options at the same time are not compatible',
          self
        )
      end

      if zadd_options.include?(:lt) && zadd_options.include?(:nx)
        raise Error.command_error(
          'ERR GT, LT, and/or NX options at the same time are not compatible',
          self
        )
      end

      if zadd_options.include?(:gt) && zadd_options.include?(:lt)
        raise Error.command_error(
          'ERR GT, LT, and/or NX options at the same time are not compatible',
          self
        )
      end

      if args.size == 1 && args[0].is_a?(Array)
        zadd_multiple_members(key, args.first, zadd_options)
      elsif args.size == 2
        score, member = args
        zadd_one_member(key, score, member, zadd_options)
      else
        raise ArgumentError, 'wrong number of arguments'
      end
    end

    def zadd_one_member(key, score, member, zadd_options = {})
      assert_scorey(score) unless score.to_s =~ /(\+|-)inf/

      with_zset_at(key) do |zset|
        if zadd_options[:incr]
          if zadd_options[:gt]
            current_score = zset.score(member.to_s)

            # NOTE: does nothing if the member doesn't exist and XX option is set.
            return nil if current_score.nil? && zadd_options[:xx]

            # NOTE: zincrby add the increment if the member doesn't exist and XX option is not set.
            return zincrby(key, score, member) if current_score.nil? && !zadd_options[:xx]

            new_score = current_score + score.to_f

            # NOTE: does nothing if the new score is not greater than the current score.
            return nil if current_score && new_score <= current_score

            # NOTE: zincrby update the score if the new score is greater than the current score.
            return zincrby(key, score, member)
          end

          if zadd_options[:lt]
            current_score = zset.score(member.to_s)

            # NOTE: does nothing if the member doesn't exist and XX option is set.
            return nil if current_score.nil? && zadd_options[:xx]

            # NOTE: zincrby add the increment if the member doesn't exist and XX option is not set.
            return zincrby(key, score, member) if current_score.nil? && !zadd_options[:xx]

            new_score = current_score + score.to_f

            # NOTE: does nothing if the new score is not less than the current score.
            return nil if current_score && new_score >= current_score

            # NOTE: zincrby update the score if the new score is less than the current score.
            return zincrby(key, score, member)
          end

          if zadd_options[:xx]
            member_present = zset.include?(member)
            return member_present ? zincrby(key, score, member) : nil
          end

          if zadd_options[:nx]
            member_present = zset.include?(member)
            return member_present ? nil : zincrby(key, score, member)
          end

          zincrby(key, score, member)
        elsif zadd_options[:gt]
          current_score = zset.score(member.to_s)
          new_score = score.to_f

          if current_score.nil?
            return false if zadd_options[:xx]

            zset.add(new_score, member.to_s)
            true
          else
            changed = new_score > current_score
            zset.add(new_score, member.to_s) if changed
            zadd_options[:ch] ? changed : false
          end
        elsif zadd_options[:lt]
          current_score = zset.score(member.to_s)
          new_score = score.to_f

          if current_score.nil?
            return false if zadd_options[:xx]

            zset.add(new_score, member.to_s)
            true
          else
            changed = new_score < current_score
            zset.add(new_score, member.to_s) if changed
            zadd_options[:ch] ? changed : false
          end
        elsif zadd_options[:xx]
          # NOTE: gt and xx options are handled at the gt branch above, so its not handled here.
          zset.add(score, member.to_s) if zset.include?(member)
          false
        elsif zadd_options[:nx]
          !zset.include?(member) && !!zset.add(score, member.to_s)
        else
          is_new = !zscore(key, member)
          old_score = zset.score(member.to_s)
          zset.add(score, member.to_s)
          if zadd_options[:ch]
            is_new || (old_score && old_score != score.to_f) # rubocop:disable Lint/FloatComparison
          else
            is_new
          end
        end
      end
    end

    private :zadd_one_member

    def zadd_multiple_members(key, args, zadd_options = {})
      args = args.each_slice(2).to_a unless args.first.is_a?(Array)
      with_zset_at(key) do |zset|
        if zadd_options[:incr]
          raise Error.command_error(
            'ERR INCR option supports a single increment-element pair',
            self
          )
        elsif zadd_options[:gt]
          args.reduce(0) do |retval, (score, member)|
            current_score = zset.score(member.to_s)
            if current_score.nil?
              unless zadd_options[:xx]
                zset.add(score.to_f, member.to_s)
                retval += 1
              end
            else
              score_f = score.to_f
              if score_f > current_score
                zset.add(score_f, member.to_s)
                retval += 1 if zadd_options[:ch]
              end
            end
            retval
          end
        elsif zadd_options[:lt]
          args.reduce(0) do |retval, (score, member)|
            current_score = zset.score(member.to_s)
            if current_score.nil?
              unless zadd_options[:xx]
                zset.add(score.to_f, member.to_s)
                retval += 1
              end
            else
              score_f = score.to_f
              if score_f < current_score
                zset.add(score_f, member.to_s)
                retval += 1 if zadd_options[:ch]
              end
            end
            retval
          end
        elsif zadd_options[:xx]
          if zadd_options[:ch]
            args.reduce(0) do |retval, (score, member)|
              if zset.include?(member)
                old_score = zset.score(member.to_s)
                zset.add(score, member.to_s)
                retval += 1 if old_score != score.to_f # rubocop:disable Lint/FloatComparison
              end
              retval
            end
          else
            args.each { |score, member| zset.include?(member) && zset.add(score, member.to_s) }
            0
          end
        elsif zadd_options[:nx]
          args.reduce(0) do |retval, (score, member)|
            unless zset.include?(member)
              zset.add(score, member.to_s)
              retval += 1
            end
            retval
          end
        else
          args.reduce(0) do |retval, (score, member)|
            is_new = !zset.include?(member)
            old_score = zset.score(member.to_s)
            zset.add(score, member.to_s)
            # rubocop:disable Lint/FloatComparison
            changed = is_new || (zadd_options[:ch] && old_score && old_score != score.to_f)
            # rubocop:enable Lint/FloatComparison
            retval += 1 if changed
            retval
          end
        end
      end
    end

    private :zadd_multiple_members

    def zcard(key)
      with_zset_at(key, &:size)
    end

    def zcount(key, min, max)
      assert_range_args(min, max)

      with_zset_at(key) do |zset|
        zset.in_range(min, max).size
      end
    end

    def zincrby(key, increment, member)
      assert_scorey(increment)
      member = member.to_s
      with_zset_at(key) do |z|
        old_score = z.include?(member) ? z.score(member) : 0
        new_score = old_score + increment
        z.add(new_score, member)
        new_score.to_f
      end
    end

    def zinterstore(destination, keys, options = {})
      assert_has_args(keys, 'zinterstore')

      data[destination] = combine_weighted_zsets(keys, options, :intersection)
      remove_expiration(destination)
      zcard(destination)
    end

    def zrange(key, start, stop, options = {})
      with_zset_at(key) do |z|
        if options[:byscore]
          # With REV, arguments are (max, min) not (min, max)
          min = options[:rev] ? stop : start
          max = options[:rev] ? start : stop
          assert_range_args(min, max)
          results = z.in_range(min, max)
          results = results.reverse if options[:rev]
          results = apply_limit(results, options[:limit])
          to_response(results, options)
        elsif options[:bylex]
          # With REV, arguments are (max, min) not (min, max)
          lex_min = options[:rev] ? stop : start
          lex_max = options[:rev] ? start : stop
          results = z.sorted.select do |_score, member|
            in_lex_range?(member, lex_min, lex_max)
          end
          results = results.reverse if options[:rev]
          results = apply_limit(results, options[:limit])
          to_response(results, options)
        else
          sorted = options[:rev] ? z.sorted.reverse : z.sorted
          start_idx = [start.to_i, -sorted.size].max
          stop_idx = stop.to_i
          to_response(sorted[start_idx..stop_idx] || [], options)
        end
      end
    end

    def in_lex_range?(member, min, max)
      return false if min != '-' && !lex_compare(member, min, :min)
      return false if max != '+' && !lex_compare(member, max, :max)

      true
    end

    def lex_compare(member, bound, direction)
      if bound.start_with?('[')
        value = bound[1..]
        direction == :min ? member >= value : member <= value
      elsif bound.start_with?('(')
        value = bound[1..]
        direction == :min ? member > value : member < value
      else
        false
      end
    end

    def zrangebyscore(key, min, max, options = {})
      assert_range_args(min, max)

      with_zset_at(key) do |zset|
        all_results = zset.in_range(min, max)
        to_response(apply_limit(all_results, options[:limit]), options)
      end
    end

    def zrank(key, member)
      with_zset_at(key) { |z| z.sorted_members.index(member.to_s) }
    end

    def zrem(key, *args)
      if !args.first.is_a?(Array)
        retval = with_zset_at(key) { |z| !!z.delete?(args.first.to_s) }
      else
        args = args.first
        if args.empty?
          retval = 0
        else
          retval = args.map { |member| !!zscore(key, member.to_s) }.count(true)
          with_zset_at(key) do |z|
            args.each { |member| z.delete?(member.to_s) }
          end
        end
      end

      retval
    end

    def zpopmin(key, count = 1)
      with_zset_at(key) do |z|
        pairs = z.sorted.first(count)
        pairs.each { |pair| z.delete?(pair.last) }
        retval = to_response(pairs, with_scores: true)
        count == 1 ? retval.first : retval
      end
    end

    def zpopmax(key, count = 1)
      with_zset_at(key) do |z|
        pairs = z.sorted.reverse.first(count)
        pairs.each { |pair| z.delete?(pair.last) }
        retval = to_response(pairs, with_scores: true)
        count == 1 ? retval.first : retval
      end
    end

    def zrevrange(key, start, stop, options = {})
      with_zset_at(key) do |z|
        to_response(z.sorted.reverse[start..stop] || [], options)
      end
    end

    def zremrangebyrank(key, start, stop)
      zrange(key, start, stop).
        each { |member| zrem(key, member) }.
        size
    end

    def zremrangebyscore(key, min, max)
      assert_range_args(min, max)

      zrangebyscore(key, min, max).
        each { |member| zrem(key, member) }.
        size
    end

    def zrevrangebyscore(key, max, min, options = {})
      assert_range_args(min, max)

      with_zset_at(key) do |zset|
        to_response(
          apply_limit(
            zset.in_range(min, max).reverse,
            options[:limit]
          ),
          options
        )
      end
    end

    def zrevrank(key, member)
      with_zset_at(key) { |z| z.sorted_members.reverse.index(member.to_s) }
    end

    def zscan(key, cursor, opts = {})
      opts = opts.merge(key: lambda { |x| x[0] })
      common_scan(zrange(key, 0, -1, withscores: true), cursor, opts)
    end

    def zscan_each(key, opts = {}, &block)
      return to_enum(:zscan_each, key, opts) unless block_given?
      cursor = 0
      loop do
        cursor, values = zscan(key, cursor, opts)
        values.each(&block)
        break if cursor == '0'
      end
    end

    def zscore(key, member)
      with_zset_at(key) do |z|
        score = z.score(member.to_s)
        score&.to_f
      end
    end

    def zmscore(key, *members)
      with_zset_at(key) do |z|
        members.map do |member|
          score = z.score(member.to_s)
          score&.to_f
        end
      end
    end

    def zunionstore(destination, keys, options = {})
      assert_has_args(keys, 'zunionstore')

      data[destination] = combine_weighted_zsets(keys, options, :union)
      remove_expiration(destination)
      zcard(destination)
    end

    def bzpopmin(*args)
      keys, timeout = extract_timeout(args)
      nonempty_zset = first_nonempty_zset(keys)

      if nonempty_zset
        member, score = zpopmin(nonempty_zset)
        [nonempty_zset, member, score]
      elsif timeout > 0
        nil
      else
        raise MockRedis::WouldBlock, "Can't block forever"
      end
    end

    def bzpopmax(*args)
      keys, timeout = extract_timeout(args)
      nonempty_zset = first_nonempty_zset(keys)

      if nonempty_zset
        member, score = zpopmax(nonempty_zset)
        [nonempty_zset, member, score]
      elsif timeout > 0
        nil
      else
        raise MockRedis::WouldBlock, "Can't block forever"
      end
    end

    def zmpop(*keys, **options)
      keys.each do |key|
        assert_zsety(key)
      end

      modifier = options.is_a?(Hash) && options[:modifier]&.to_s&.downcase || 'min'
      count = (options.is_a?(Hash) && options[:count]) || 1

      unless %w[min max].include?(modifier)
        raise ArgumentError, 'Pick either MIN or MAX'
      end

      keys.each do |key|
        record_count = zcard(key)
        next if record_count.zero?

        values = [count, record_count].min.times.map do
          modifier == 'min' ? zpopmin(key) : zpopmax(key)
        end

        return [key, values]
      end

      nil
    end

    def bzmpop(timeout, *keys, **options)
      timeout = assert_valid_timeout(timeout)

      keys.each do |key|
        assert_zsety(key)
      end

      modifier = options.is_a?(Hash) && options[:modifier]&.to_s&.downcase || 'min'
      count = (options.is_a?(Hash) && options[:count]) || 1

      unless %w[min max].include?(modifier)
        raise ArgumentError, 'Pick either MIN or MAX'
      end

      keys.each do |key|
        record_count = zcard(key)
        next if record_count.zero?

        values = [count, record_count].min.times.map do
          modifier == 'min' ? zpopmin(key) : zpopmax(key)
        end

        return [key, values]
      end

      if timeout > 0
        nil
      else
        raise MockRedis::WouldBlock, "Can't block forever"
      end
    end

    private

    def apply_limit(collection, limit)
      if limit
        if limit.is_a?(Array) && limit.length == 2
          offset, count = limit
          collection.drop(offset).take(count)
        else
          raise Error.syntax_error(self)
        end
      else
        collection
      end
    end

    def to_response(score_member_pairs, options)
      score_member_pairs.map do |(score, member)|
        if options[:with_scores] || options[:withscores]
          [member, score.to_f]
        else
          member
        end
      end
    end

    def combine_weighted_zsets(keys, options, how)
      weights = options.fetch(:weights, keys.map { 1 })
      if weights.length != keys.length
        raise Error.syntax_error(self)
      end

      aggregator = case options.fetch(:aggregate, :sum).to_s.downcase.to_sym
                   when :sum
                     proc { |a, b| [a, b].compact.reduce(&:+) }
                   when :min
                     proc { |a, b| [a, b].compact.min }
                   when :max
                     proc { |a, b| [a, b].compact.max }
                   else
                     raise Error.syntax_error(self)
                   end

      with_zsets_at(*keys, coercible: true) do |*zsets|
        zsets.zip(weights).map do |(zset, weight)|
          zset.reduce(Zset.new) do |acc, (score, member)|
            acc.add(score * weight, member)
          end
        end.reduce do |za, zb|
          za.send(how, zb, &aggregator)
        end
      end
    end

    def coerce_to_zset(set)
      zset = Zset.new
      set.each do |member|
        zset.add(1.0, member)
      end
      zset
    end

    def with_zset_at(key, coercible: false, &blk)
      if coercible
        with_thing_at(key, :assert_coercible_zsety, proc { Zset.new }) do |value|
          blk.call value.is_a?(Set) ? coerce_to_zset(value) : value
        end
      else
        with_thing_at(key, :assert_zsety, proc { Zset.new }, &blk)
      end
    end

    def with_zsets_at(*keys, coercible: false, &blk)
      if keys.length == 1
        with_zset_at(keys.first, coercible: coercible, &blk)
      else
        with_zset_at(keys.first, coercible: coercible) do |set|
          with_zsets_at(*(keys[1..]), coercible: coercible) do |*sets|
            yield(*([set] + sets))
          end
        end
      end
    end

    def zsety?(key)
      data[key].nil? || data[key].is_a?(Zset)
    end

    def coercible_zsety?(key)
      zsety?(key) || data[key].is_a?(Set)
    end

    def assert_zsety(key)
      unless zsety?(key)
        raise Error.wrong_type_error(self)
      end
    end

    def assert_coercible_zsety(key)
      unless coercible_zsety?(key)
        raise Error.wrong_type_error(self)
      end
    end

    def looks_like_float?(x)
      # ugh, exceptions for flow control.
      !!Float(x) rescue false
    end

    def assert_scorey(value, message = 'ERR value is not a valid float')
      return if value.to_s =~ /\(?(-|\+)inf/

      value = $1 if value.to_s =~ /\((.*)/

      assert_type(value)

      raise Error.command_error(message, self) unless looks_like_float?(value)
    end

    def assert_range_args(min, max)
      [min, max].each do |value|
        assert_scorey(value, 'ERR min or max is not a float')
      end
    end

    def first_nonempty_zset(keys)
      keys.find { |k| zcard(k) > 0 }
    end
  end
end
