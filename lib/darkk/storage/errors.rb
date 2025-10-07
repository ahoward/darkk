require_relative '../logger'

module Darkk
  class Storage
    # Base error class for all storage-related errors with structured logging
    class StorageError < StandardError
      include Darkk::ErrorLogging

      attr_reader :error_code, :recovery_suggestions, :operation_context

      def initialize(message = nil, context: {}, error_code: nil, recovery_suggestions: [], cause: nil)
        @error_code = error_code
        @recovery_suggestions = recovery_suggestions
        @operation_context = context[:operation] || 'unknown'

        super(message, context: context, cause: cause)
      end

      # Get structured error response for API consumption
      def to_error_response
        {
          status: 'error',
          error: {
            type: self.class.name.split('::').last,
            code: @error_code,
            message: message,
            context: @context,
            recovery_suggestions: @recovery_suggestions,
            timestamp: @logged_at&.iso8601
          }
        }
      end

      # Check if error is recoverable based on type and context
      def recoverable?
        !@recovery_suggestions.empty?
      end

      # Get primary recovery action
      def primary_recovery_action
        @recovery_suggestions.first
      end
    end

    class ContentNotFoundError < StorageError
      def initialize(storage_key, context: {})
        recovery_suggestions = [
          'Verify storage key is correct',
          'Check if content was successfully stored',
          'Try alternative storage backends if configured',
          'Verify storage backend connectivity'
        ]

        super(
          "Content not found for storage key: #{storage_key}",
          context: context.merge(storage_key: storage_key),
          error_code: 'CONTENT_NOT_FOUND',
          recovery_suggestions: recovery_suggestions
        )
      end

      def storage_key
        @context[:storage_key]
      end
    end

    class ChecksumMismatchError < StorageError
      def initialize(expected, actual, context: {})
        recovery_suggestions = [
          'Re-download and store content again',
          'Verify storage backend integrity',
          'Check for concurrent modifications',
          'Consider content was corrupted during transmission'
        ]

        super(
          "Checksum mismatch - expected: #{expected}, actual: #{actual}",
          context: context.merge(
            expected_checksum: expected,
            actual_checksum: actual,
            checksum_algorithm: context[:algorithm] || 'sha256'
          ),
          error_code: 'CHECKSUM_MISMATCH',
          recovery_suggestions: recovery_suggestions
        )
      end

      def expected_checksum
        @context[:expected_checksum]
      end

      def actual_checksum
        @context[:actual_checksum]
      end

      def checksum_algorithm
        @context[:checksum_algorithm]
      end
    end

    class InsufficientSpaceError < StorageError
      def initialize(message = nil, context: {})
        default_message = "Insufficient storage space available"
        recovery_suggestions = [
          'Free up disk space',
          'Configure additional storage backends',
          'Enable automatic cleanup of old content',
          'Consider moving to cloud storage',
          'Increase storage quota if using cloud provider'
        ]

        # Add space information to context if available
        enhanced_context = context.dup
        if context[:available_space] && context[:required_space]
          enhanced_context[:space_deficit] = context[:required_space] - context[:available_space]
        end

        super(
          message || default_message,
          context: enhanced_context,
          error_code: 'INSUFFICIENT_SPACE',
          recovery_suggestions: recovery_suggestions
        )
      end

      def available_space
        @context[:available_space]
      end

      def required_space
        @context[:required_space]
      end

      def space_deficit
        @context[:space_deficit]
      end
    end

    class AccessDeniedError < StorageError
      def initialize(path = nil, context: {})
        message = path ? "Access denied to path: #{path}" : "Access denied"
        recovery_suggestions = [
          'Check file/directory permissions',
          'Verify process has necessary access rights',
          'Run with appropriate user privileges',
          'Check if path exists and is accessible',
          'Verify storage backend authentication'
        ]

        super(
          message,
          context: context.merge(path: path).compact,
          error_code: 'ACCESS_DENIED',
          recovery_suggestions: recovery_suggestions
        )
      end

      def path
        @context[:path]
      end
    end

    class BackendError < StorageError
      def initialize(backend_name, original_error = nil, context: {})
        recovery_suggestions = [
          'Check backend configuration',
          'Verify backend service is running',
          'Test network connectivity to backend',
          'Try alternative backend if configured',
          'Check backend authentication credentials'
        ]

        error_message = "Backend '#{backend_name}' error"
        error_message += ": #{original_error.message}" if original_error

        super(
          error_message,
          context: context.merge(
            backend_name: backend_name,
            backend_error: original_error&.class&.name
          ),
          error_code: 'BACKEND_ERROR',
          recovery_suggestions: recovery_suggestions,
          cause: original_error
        )
      end

      def backend_name
        @context[:backend_name]
      end

      def backend_error_class
        @context[:backend_error]
      end
    end

    class ConfigurationError < StorageError
      def initialize(config_key = nil, context: {})
        recovery_suggestions = [
          'Verify configuration file exists and is readable',
          'Check configuration syntax and format',
          'Ensure all required configuration keys are present',
          'Validate configuration values are correct',
          'Review configuration documentation'
        ]

        message = config_key ?
          "Configuration error for key: #{config_key}" :
          "Storage configuration error"

        super(
          message,
          context: context.merge(config_key: config_key).compact,
          error_code: 'CONFIGURATION_ERROR',
          recovery_suggestions: recovery_suggestions
        )
      end

      def config_key
        @context[:config_key]
      end
    end

    class AuthenticationError < StorageError
      def initialize(backend_name = nil, context: {})
        recovery_suggestions = [
          'Verify authentication credentials are correct',
          'Check if credentials have expired',
          'Ensure necessary permissions are granted',
          'Test credentials with backend service directly',
          'Review authentication configuration'
        ]

        message = backend_name ?
          "Authentication failed for backend: #{backend_name}" :
          "Storage authentication failed"

        super(
          message,
          context: context.merge(backend_name: backend_name).compact,
          error_code: 'AUTHENTICATION_ERROR',
          recovery_suggestions: recovery_suggestions
        )
      end

      def backend_name
        @context[:backend_name]
      end
    end

    class ValidationError < StorageError
      def initialize(validation_type, details = nil, context: {})
        recovery_suggestions = [
          'Verify content format and structure',
          'Check content size and encoding',
          'Validate content against expected schema',
          'Review content source for corruption',
          'Try re-downloading original content'
        ]

        message = "Content validation failed: #{validation_type}"
        message += " - #{details}" if details

        super(
          message,
          context: context.merge(
            validation_type: validation_type,
            validation_details: details
          ),
          error_code: 'VALIDATION_ERROR',
          recovery_suggestions: recovery_suggestions
        )
      end

      def validation_type
        @context[:validation_type]
      end

      def validation_details
        @context[:validation_details]
      end
    end

    class OperationTimeoutError < StorageError
      def initialize(operation, timeout_seconds, context: {})
        recovery_suggestions = [
          'Increase operation timeout value',
          'Check network connectivity',
          'Verify backend service performance',
          'Try operation again during off-peak hours',
          'Consider breaking operation into smaller chunks'
        ]

        super(
          "Operation '#{operation}' timed out after #{timeout_seconds} seconds",
          context: context.merge(
            operation: operation,
            timeout_seconds: timeout_seconds
          ),
          error_code: 'OPERATION_TIMEOUT',
          recovery_suggestions: recovery_suggestions
        )
      end

      def operation
        @context[:operation]
      end

      def timeout_seconds
        @context[:timeout_seconds]
      end
    end

    class ConcurrencyError < StorageError
      def initialize(resource, context: {})
        recovery_suggestions = [
          'Retry operation with exponential backoff',
          'Use exclusive locks if available',
          'Coordinate concurrent operations',
          'Consider queueing operations',
          'Implement optimistic concurrency control'
        ]

        super(
          "Concurrency conflict accessing resource: #{resource}",
          context: context.merge(resource: resource),
          error_code: 'CONCURRENCY_ERROR',
          recovery_suggestions: recovery_suggestions
        )
      end

      def resource
        @context[:resource]
      end
    end

    class IntegrityError < StorageError
      def initialize(check_type, details = nil, context: {})
        recovery_suggestions = [
          'Verify source data integrity',
          'Re-download and store content',
          'Check storage backend for corruption',
          'Run integrity verification on all related content',
          'Consider content source may be compromised'
        ]

        message = "Data integrity violation: #{check_type}"
        message += " - #{details}" if details

        super(
          message,
          context: context.merge(
            integrity_check: check_type,
            integrity_details: details
          ),
          error_code: 'INTEGRITY_ERROR',
          recovery_suggestions: recovery_suggestions
        )
      end

      def integrity_check
        @context[:integrity_check]
      end

      def integrity_details
        @context[:integrity_details]
      end
    end
  end
end