# The pg gem's exception classes: one per SQLSTATE of PostgreSQL 18's
# errcodes.txt, each under its code class's first entry.
require "pg/errors"

module PG
  class Error
    attr_reader :connection

    alias initialize initialize # no redefinition warning

    # result comes second and positional from pg/errors.rb's own callers.
    def initialize(message = nil, given = nil, connection: nil, result: nil)
      super(message)
      @result = given || result
      @connection = connection
    end
  end

  class UnableToSend < Error; end
  class InvalidResultStatus < Error; end
  class NoResultError < Error; end
  class InvalidChangeOfResultFields < Error; end
  class NotAllCopyDataRetrieved < Error; end
  class LostCopyState < Error; end
  class NotInBlockingMode < Error; end

  # Raised inside Connection#transaction to roll back without an error.
  class RollbackTransaction < StandardError; end

  class SqlStatementNotYetComplete < ServerError; end
  class ConnectionDoesNotExist < ConnectionException; end
  class ConnectionFailure < ConnectionException; end
  class SqlclientUnableToEstablishSqlconnection < ConnectionException; end
  class SqlserverRejectedEstablishmentOfSqlconnection < ConnectionException; end
  class TransactionResolutionUnknown < ConnectionException; end
  class ProtocolViolation < ConnectionException; end
  class TriggeredActionException < ServerError; end
  class InvalidTransactionInitiation < ServerError; end
  class LocatorException < ServerError; end
  class LEInvalidSpecification < LocatorException; end
  class InvalidGrantor < ServerError; end
  class InvalidGrantOperation < InvalidGrantor; end
  class InvalidRoleSpecification < ServerError; end
  class DiagnosticsException < ServerError; end
  class StackedDiagnosticsAccessedWithoutActiveHandler < DiagnosticsException; end
  class InvalidArgumentForXquery < ServerError; end
  class CaseNotFound < ServerError; end
  class CardinalityViolation < ServerError; end
  class ArraySubscriptError < DataException; end
  class CharacterNotInRepertoire < DataException; end
  class DatetimeFieldOverflow < DataException; end
  class ErrorInAssignment < DataException; end
  class EscapeCharacterConflict < DataException; end
  class IndicatorOverflow < DataException; end
  class IntervalFieldOverflow < DataException; end
  class InvalidArgumentForLog < DataException; end
  class InvalidArgumentForNtile < DataException; end
  class InvalidArgumentForNthValue < DataException; end
  class InvalidArgumentForPowerFunction < DataException; end
  class InvalidArgumentForWidthBucketFunction < DataException; end
  class InvalidCharacterValueForCast < DataException; end
  class InvalidDatetimeFormat < DataException; end
  class InvalidEscapeCharacter < DataException; end
  class InvalidEscapeOctet < DataException; end
  class InvalidEscapeSequence < DataException; end
  class NonstandardUseOfEscapeCharacter < DataException; end
  class InvalidIndicatorParameterValue < DataException; end
  class InvalidParameterValue < DataException; end
  class InvalidPrecedingOrFollowingSize < DataException; end
  class InvalidRegularExpression < DataException; end
  class InvalidRowCountInLimitClause < DataException; end
  class InvalidRowCountInResultOffsetClause < DataException; end
  class InvalidTablesampleArgument < DataException; end
  class InvalidTablesampleRepeat < DataException; end
  class InvalidTimeZoneDisplacementValue < DataException; end
  class InvalidUseOfEscapeCharacter < DataException; end
  class MostSpecificTypeMismatch < DataException; end
  class NullValueNotAllowed < DataException; end
  class NullValueNoIndicatorParameter < DataException; end
  class SequenceGeneratorLimitExceeded < DataException; end
  class StringDataLengthMismatch < DataException; end
  class SubstringError < DataException; end
  class TrimError < DataException; end
  class UnterminatedCString < DataException; end
  class ZeroLengthCharacterString < DataException; end
  class FloatingPointException < DataException; end
  class InvalidBinaryRepresentation < DataException; end
  class BadCopyFileFormat < DataException; end
  class UntranslatableCharacter < DataException; end
  class DatumVersionMismatch < DataException; end
  class NotAnXmlDocument < DataException; end
  class InvalidXmlDocument < DataException; end
  class InvalidXmlContent < DataException; end
  class InvalidXmlComment < DataException; end
  class InvalidXmlProcessingInstruction < DataException; end
  class DuplicateJsonObjectKeyValue < DataException; end
  class InvalidArgumentForSqlJsonDatetimeFunction < DataException; end
  class InvalidJsonText < DataException; end
  class InvalidSqlJsonSubscript < DataException; end
  class MoreThanOneSqlJsonItem < DataException; end
  class NoSqlJsonItem < DataException; end
  class NonNumericSqlJsonItem < DataException; end
  class NonUniqueKeysInAJsonObject < DataException; end
  class SingletonSqlJsonItemRequired < DataException; end
  class SqlJsonArrayNotFound < DataException; end
  class SqlJsonMemberNotFound < DataException; end
  class SqlJsonNumberNotFound < DataException; end
  class SqlJsonObjectNotFound < DataException; end
  class TooManyJsonArrayElements < DataException; end
  class TooManyJsonObjectMembers < DataException; end
  class SqlJsonScalarRequired < DataException; end
  class SqlJsonItemCannotBeCastToTargetType < DataException; end
  class RestrictViolation < IntegrityConstraintViolation; end
  class InvalidCursorState < ServerError; end
  class ActiveSqlTransaction < InvalidTransactionState; end
  class BranchTransactionAlreadyActive < InvalidTransactionState; end
  class HeldCursorRequiresSameIsolationLevel < InvalidTransactionState; end
  class InappropriateAccessModeForBranchTransaction < InvalidTransactionState; end
  class InappropriateIsolationLevelForBranchTransaction < InvalidTransactionState; end
  class NoActiveSqlTransactionForBranchTransaction < InvalidTransactionState; end
  class ReadOnlySqlTransaction < InvalidTransactionState; end
  class SchemaAndDataStatementMixingNotSupported < InvalidTransactionState; end
  class NoActiveSqlTransaction < InvalidTransactionState; end
  class IdleInTransactionSessionTimeout < InvalidTransactionState; end
  class TransactionTimeout < InvalidTransactionState; end
  class TriggeredDataChangeViolation < ServerError; end
  class DependentPrivilegeDescriptorsStillExist < ServerError; end
  class DependentObjectsStillExist < DependentPrivilegeDescriptorsStillExist; end
  class InvalidTransactionTermination < ServerError; end
  class SqlRoutineException < ServerError; end
  class SREFunctionExecutedNoReturnStatement < SqlRoutineException; end
  class SREModifyingSqlDataNotPermitted < SqlRoutineException; end
  class SREProhibitedSqlStatementAttempted < SqlRoutineException; end
  class SREReadingSqlDataNotPermitted < SqlRoutineException; end
  class InvalidCursorName < ServerError; end
  class ExternalRoutineException < ServerError; end
  class EREContainingSqlNotPermitted < ExternalRoutineException; end
  class EREModifyingSqlDataNotPermitted < ExternalRoutineException; end
  class EREProhibitedSqlStatementAttempted < ExternalRoutineException; end
  class EREReadingSqlDataNotPermitted < ExternalRoutineException; end
  class ExternalRoutineInvocationException < ServerError; end
  class ERIEInvalidSqlstateReturned < ExternalRoutineInvocationException; end
  class ERIENullValueNotAllowed < ExternalRoutineInvocationException; end
  class ERIETriggerProtocolViolated < ExternalRoutineInvocationException; end
  class ERIESrfProtocolViolated < ExternalRoutineInvocationException; end
  class ERIEEventTriggerProtocolViolated < ExternalRoutineInvocationException; end
  class SavepointException < ServerError; end
  class SEInvalidSpecification < SavepointException; end
  class InvalidSchemaName < ServerError; end
  class TRIntegrityConstraintViolation < TransactionRollback; end
  class TRStatementCompletionUnknown < TransactionRollback; end
  class InsufficientPrivilege < SyntaxErrorOrAccessRuleViolation; end
  class CannotCoerce < SyntaxErrorOrAccessRuleViolation; end
  class GroupingError < SyntaxErrorOrAccessRuleViolation; end
  class WindowingError < SyntaxErrorOrAccessRuleViolation; end
  class InvalidRecursion < SyntaxErrorOrAccessRuleViolation; end
  class InvalidForeignKey < SyntaxErrorOrAccessRuleViolation; end
  class InvalidName < SyntaxErrorOrAccessRuleViolation; end
  class NameTooLong < SyntaxErrorOrAccessRuleViolation; end
  class ReservedName < SyntaxErrorOrAccessRuleViolation; end
  class DatatypeMismatch < SyntaxErrorOrAccessRuleViolation; end
  class IndeterminateDatatype < SyntaxErrorOrAccessRuleViolation; end
  class CollationMismatch < SyntaxErrorOrAccessRuleViolation; end
  class IndeterminateCollation < SyntaxErrorOrAccessRuleViolation; end
  class WrongObjectType < SyntaxErrorOrAccessRuleViolation; end
  class GeneratedAlways < SyntaxErrorOrAccessRuleViolation; end
  class UndefinedFunction < SyntaxErrorOrAccessRuleViolation; end
  class UndefinedParameter < SyntaxErrorOrAccessRuleViolation; end
  class UndefinedObject < SyntaxErrorOrAccessRuleViolation; end
  class DuplicateColumn < SyntaxErrorOrAccessRuleViolation; end
  class DuplicateCursor < SyntaxErrorOrAccessRuleViolation; end
  class DuplicateFunction < SyntaxErrorOrAccessRuleViolation; end
  class DuplicatePstatement < SyntaxErrorOrAccessRuleViolation; end
  class DuplicateSchema < SyntaxErrorOrAccessRuleViolation; end
  class DuplicateTable < SyntaxErrorOrAccessRuleViolation; end
  class DuplicateAlias < SyntaxErrorOrAccessRuleViolation; end
  class DuplicateObject < SyntaxErrorOrAccessRuleViolation; end
  class AmbiguousColumn < SyntaxErrorOrAccessRuleViolation; end
  class AmbiguousFunction < SyntaxErrorOrAccessRuleViolation; end
  class AmbiguousParameter < SyntaxErrorOrAccessRuleViolation; end
  class AmbiguousAlias < SyntaxErrorOrAccessRuleViolation; end
  class InvalidColumnReference < SyntaxErrorOrAccessRuleViolation; end
  class InvalidColumnDefinition < SyntaxErrorOrAccessRuleViolation; end
  class InvalidCursorDefinition < SyntaxErrorOrAccessRuleViolation; end
  class InvalidDatabaseDefinition < SyntaxErrorOrAccessRuleViolation; end
  class InvalidFunctionDefinition < SyntaxErrorOrAccessRuleViolation; end
  class InvalidPstatementDefinition < SyntaxErrorOrAccessRuleViolation; end
  class InvalidSchemaDefinition < SyntaxErrorOrAccessRuleViolation; end
  class InvalidTableDefinition < SyntaxErrorOrAccessRuleViolation; end
  class InvalidObjectDefinition < SyntaxErrorOrAccessRuleViolation; end
  class WithCheckOptionViolation < ServerError; end
  class DiskFull < InsufficientResources; end
  class OutOfMemory < InsufficientResources; end
  class TooManyConnections < InsufficientResources; end
  class ConfigurationLimitExceeded < InsufficientResources; end
  class ProgramLimitExceeded < ServerError; end
  class StatementTooComplex < ProgramLimitExceeded; end
  class TooManyColumns < ProgramLimitExceeded; end
  class TooManyArguments < ProgramLimitExceeded; end
  class ObjectInUse < ObjectNotInPrerequisiteState; end
  class CantChangeRuntimeParam < ObjectNotInPrerequisiteState; end
  class UnsafeNewEnumValueUsage < ObjectNotInPrerequisiteState; end
  class CrashShutdown < OperatorIntervention; end
  class CannotConnectNow < OperatorIntervention; end
  class DatabaseDropped < OperatorIntervention; end
  class IdleSessionTimeout < OperatorIntervention; end
  class SystemError < ServerError; end
  class IoError < SystemError; end
  class UndefinedFile < SystemError; end
  class DuplicateFile < SystemError; end
  class FileNameTooLong < SystemError; end
  class ConfigFileError < ServerError; end
  class LockFileExists < ConfigFileError; end
  class FdwError < ServerError; end
  class FdwColumnNameNotFound < FdwError; end
  class FdwDynamicParameterValueNeeded < FdwError; end
  class FdwFunctionSequenceError < FdwError; end
  class FdwInconsistentDescriptorInformation < FdwError; end
  class FdwInvalidAttributeValue < FdwError; end
  class FdwInvalidColumnName < FdwError; end
  class FdwInvalidColumnNumber < FdwError; end
  class FdwInvalidDataType < FdwError; end
  class FdwInvalidDataTypeDescriptors < FdwError; end
  class FdwInvalidDescriptorFieldIdentifier < FdwError; end
  class FdwInvalidHandle < FdwError; end
  class FdwInvalidOptionIndex < FdwError; end
  class FdwInvalidOptionName < FdwError; end
  class FdwInvalidStringLengthOrBufferLength < FdwError; end
  class FdwInvalidStringFormat < FdwError; end
  class FdwInvalidUseOfNullPointer < FdwError; end
  class FdwTooManyHandles < FdwError; end
  class FdwOutOfMemory < FdwError; end
  class FdwNoSchemas < FdwError; end
  class FdwOptionNameNotFound < FdwError; end
  class FdwReplyHandle < FdwError; end
  class FdwSchemaNotFound < FdwError; end
  class FdwTableNotFound < FdwError; end
  class FdwUnableToCreateExecution < FdwError; end
  class FdwUnableToCreateReply < FdwError; end
  class FdwUnableToEstablishConnection < FdwError; end
  class PlpgsqlError < ServerError; end
  class RaiseException < PlpgsqlError; end
  class NoDataFound < PlpgsqlError; end
  class TooManyRows < PlpgsqlError; end
  class AssertFailure < PlpgsqlError; end
  class DataCorrupted < InternalError; end
  class IndexCorrupted < InternalError; end

  # SQLSTATE, or its first two characters, to class.
  ERROR_CLASSES = {
    "03" => SqlStatementNotYetComplete,
    "03000" => SqlStatementNotYetComplete,
    "08" => ConnectionException,
    "08000" => ConnectionException,
    "08003" => ConnectionDoesNotExist,
    "08006" => ConnectionFailure,
    "08001" => SqlclientUnableToEstablishSqlconnection,
    "08004" => SqlserverRejectedEstablishmentOfSqlconnection,
    "08007" => TransactionResolutionUnknown,
    "08P01" => ProtocolViolation,
    "09" => TriggeredActionException,
    "09000" => TriggeredActionException,
    "0A" => FeatureNotSupported,
    "0A000" => FeatureNotSupported,
    "0B" => InvalidTransactionInitiation,
    "0B000" => InvalidTransactionInitiation,
    "0F" => LocatorException,
    "0F000" => LocatorException,
    "0F001" => LEInvalidSpecification,
    "0L" => InvalidGrantor,
    "0L000" => InvalidGrantor,
    "0LP01" => InvalidGrantOperation,
    "0P" => InvalidRoleSpecification,
    "0P000" => InvalidRoleSpecification,
    "0Z" => DiagnosticsException,
    "0Z000" => DiagnosticsException,
    "0Z002" => StackedDiagnosticsAccessedWithoutActiveHandler,
    "10" => InvalidArgumentForXquery,
    "10608" => InvalidArgumentForXquery,
    "20" => CaseNotFound,
    "20000" => CaseNotFound,
    "21" => CardinalityViolation,
    "21000" => CardinalityViolation,
    "22" => DataException,
    "22000" => DataException,
    "2202E" => ArraySubscriptError,
    "22021" => CharacterNotInRepertoire,
    "22008" => DatetimeFieldOverflow,
    "22012" => DivisionByZero,
    "22005" => ErrorInAssignment,
    "2200B" => EscapeCharacterConflict,
    "22022" => IndicatorOverflow,
    "22015" => IntervalFieldOverflow,
    "2201E" => InvalidArgumentForLog,
    "22014" => InvalidArgumentForNtile,
    "22016" => InvalidArgumentForNthValue,
    "2201F" => InvalidArgumentForPowerFunction,
    "2201G" => InvalidArgumentForWidthBucketFunction,
    "22018" => InvalidCharacterValueForCast,
    "22007" => InvalidDatetimeFormat,
    "22019" => InvalidEscapeCharacter,
    "2200D" => InvalidEscapeOctet,
    "22025" => InvalidEscapeSequence,
    "22P06" => NonstandardUseOfEscapeCharacter,
    "22010" => InvalidIndicatorParameterValue,
    "22023" => InvalidParameterValue,
    "22013" => InvalidPrecedingOrFollowingSize,
    "2201B" => InvalidRegularExpression,
    "2201W" => InvalidRowCountInLimitClause,
    "2201X" => InvalidRowCountInResultOffsetClause,
    "2202H" => InvalidTablesampleArgument,
    "2202G" => InvalidTablesampleRepeat,
    "22009" => InvalidTimeZoneDisplacementValue,
    "2200C" => InvalidUseOfEscapeCharacter,
    "2200G" => MostSpecificTypeMismatch,
    "22004" => NullValueNotAllowed,
    "22002" => NullValueNoIndicatorParameter,
    "22003" => NumericValueOutOfRange,
    "2200H" => SequenceGeneratorLimitExceeded,
    "22026" => StringDataLengthMismatch,
    "22001" => StringDataRightTruncation,
    "22011" => SubstringError,
    "22027" => TrimError,
    "22024" => UnterminatedCString,
    "2200F" => ZeroLengthCharacterString,
    "22P01" => FloatingPointException,
    "22P02" => InvalidTextRepresentation,
    "22P03" => InvalidBinaryRepresentation,
    "22P04" => BadCopyFileFormat,
    "22P05" => UntranslatableCharacter,
    "22P07" => DatumVersionMismatch,
    "2200L" => NotAnXmlDocument,
    "2200M" => InvalidXmlDocument,
    "2200N" => InvalidXmlContent,
    "2200S" => InvalidXmlComment,
    "2200T" => InvalidXmlProcessingInstruction,
    "22030" => DuplicateJsonObjectKeyValue,
    "22031" => InvalidArgumentForSqlJsonDatetimeFunction,
    "22032" => InvalidJsonText,
    "22033" => InvalidSqlJsonSubscript,
    "22034" => MoreThanOneSqlJsonItem,
    "22035" => NoSqlJsonItem,
    "22036" => NonNumericSqlJsonItem,
    "22037" => NonUniqueKeysInAJsonObject,
    "22038" => SingletonSqlJsonItemRequired,
    "22039" => SqlJsonArrayNotFound,
    "2203A" => SqlJsonMemberNotFound,
    "2203B" => SqlJsonNumberNotFound,
    "2203C" => SqlJsonObjectNotFound,
    "2203D" => TooManyJsonArrayElements,
    "2203E" => TooManyJsonObjectMembers,
    "2203F" => SqlJsonScalarRequired,
    "2203G" => SqlJsonItemCannotBeCastToTargetType,
    "23" => IntegrityConstraintViolation,
    "23000" => IntegrityConstraintViolation,
    "23001" => RestrictViolation,
    "23502" => NotNullViolation,
    "23503" => ForeignKeyViolation,
    "23505" => UniqueViolation,
    "23514" => CheckViolation,
    "23P01" => ExclusionViolation,
    "24" => InvalidCursorState,
    "24000" => InvalidCursorState,
    "25" => InvalidTransactionState,
    "25000" => InvalidTransactionState,
    "25001" => ActiveSqlTransaction,
    "25002" => BranchTransactionAlreadyActive,
    "25008" => HeldCursorRequiresSameIsolationLevel,
    "25003" => InappropriateAccessModeForBranchTransaction,
    "25004" => InappropriateIsolationLevelForBranchTransaction,
    "25005" => NoActiveSqlTransactionForBranchTransaction,
    "25006" => ReadOnlySqlTransaction,
    "25007" => SchemaAndDataStatementMixingNotSupported,
    "25P01" => NoActiveSqlTransaction,
    "25P02" => InFailedSqlTransaction,
    "25P03" => IdleInTransactionSessionTimeout,
    "25P04" => TransactionTimeout,
    "26" => InvalidSqlStatementName,
    "26000" => InvalidSqlStatementName,
    "27" => TriggeredDataChangeViolation,
    "27000" => TriggeredDataChangeViolation,
    "28" => InvalidAuthorizationSpecification,
    "28000" => InvalidAuthorizationSpecification,
    "28P01" => InvalidPassword,
    "2B" => DependentPrivilegeDescriptorsStillExist,
    "2B000" => DependentPrivilegeDescriptorsStillExist,
    "2BP01" => DependentObjectsStillExist,
    "2D" => InvalidTransactionTermination,
    "2D000" => InvalidTransactionTermination,
    "2F" => SqlRoutineException,
    "2F000" => SqlRoutineException,
    "2F005" => SREFunctionExecutedNoReturnStatement,
    "2F002" => SREModifyingSqlDataNotPermitted,
    "2F003" => SREProhibitedSqlStatementAttempted,
    "2F004" => SREReadingSqlDataNotPermitted,
    "34" => InvalidCursorName,
    "34000" => InvalidCursorName,
    "38" => ExternalRoutineException,
    "38000" => ExternalRoutineException,
    "38001" => EREContainingSqlNotPermitted,
    "38002" => EREModifyingSqlDataNotPermitted,
    "38003" => EREProhibitedSqlStatementAttempted,
    "38004" => EREReadingSqlDataNotPermitted,
    "39" => ExternalRoutineInvocationException,
    "39000" => ExternalRoutineInvocationException,
    "39001" => ERIEInvalidSqlstateReturned,
    "39004" => ERIENullValueNotAllowed,
    "39P01" => ERIETriggerProtocolViolated,
    "39P02" => ERIESrfProtocolViolated,
    "39P03" => ERIEEventTriggerProtocolViolated,
    "3B" => SavepointException,
    "3B000" => SavepointException,
    "3B001" => SEInvalidSpecification,
    "3D" => InvalidCatalogName,
    "3D000" => InvalidCatalogName,
    "3F" => InvalidSchemaName,
    "3F000" => InvalidSchemaName,
    "40" => TransactionRollback,
    "40000" => TransactionRollback,
    "40002" => TRIntegrityConstraintViolation,
    "40001" => TRSerializationFailure,
    "40003" => TRStatementCompletionUnknown,
    "40P01" => TRDeadlockDetected,
    "42" => SyntaxErrorOrAccessRuleViolation,
    "42000" => SyntaxErrorOrAccessRuleViolation,
    "42601" => SyntaxError,
    "42501" => InsufficientPrivilege,
    "42846" => CannotCoerce,
    "42803" => GroupingError,
    "42P20" => WindowingError,
    "42P19" => InvalidRecursion,
    "42830" => InvalidForeignKey,
    "42602" => InvalidName,
    "42622" => NameTooLong,
    "42939" => ReservedName,
    "42804" => DatatypeMismatch,
    "42P18" => IndeterminateDatatype,
    "42P21" => CollationMismatch,
    "42P22" => IndeterminateCollation,
    "42809" => WrongObjectType,
    "428C9" => GeneratedAlways,
    "42703" => UndefinedColumn,
    "42883" => UndefinedFunction,
    "42P01" => UndefinedTable,
    "42P02" => UndefinedParameter,
    "42704" => UndefinedObject,
    "42701" => DuplicateColumn,
    "42P03" => DuplicateCursor,
    "42P04" => DuplicateDatabase,
    "42723" => DuplicateFunction,
    "42P05" => DuplicatePstatement,
    "42P06" => DuplicateSchema,
    "42P07" => DuplicateTable,
    "42712" => DuplicateAlias,
    "42710" => DuplicateObject,
    "42702" => AmbiguousColumn,
    "42725" => AmbiguousFunction,
    "42P08" => AmbiguousParameter,
    "42P09" => AmbiguousAlias,
    "42P10" => InvalidColumnReference,
    "42611" => InvalidColumnDefinition,
    "42P11" => InvalidCursorDefinition,
    "42P12" => InvalidDatabaseDefinition,
    "42P13" => InvalidFunctionDefinition,
    "42P14" => InvalidPstatementDefinition,
    "42P15" => InvalidSchemaDefinition,
    "42P16" => InvalidTableDefinition,
    "42P17" => InvalidObjectDefinition,
    "44" => WithCheckOptionViolation,
    "44000" => WithCheckOptionViolation,
    "53" => InsufficientResources,
    "53000" => InsufficientResources,
    "53100" => DiskFull,
    "53200" => OutOfMemory,
    "53300" => TooManyConnections,
    "53400" => ConfigurationLimitExceeded,
    "54" => ProgramLimitExceeded,
    "54000" => ProgramLimitExceeded,
    "54001" => StatementTooComplex,
    "54011" => TooManyColumns,
    "54023" => TooManyArguments,
    "55" => ObjectNotInPrerequisiteState,
    "55000" => ObjectNotInPrerequisiteState,
    "55006" => ObjectInUse,
    "55P02" => CantChangeRuntimeParam,
    "55P03" => LockNotAvailable,
    "55P04" => UnsafeNewEnumValueUsage,
    "57" => OperatorIntervention,
    "57000" => OperatorIntervention,
    "57014" => QueryCanceled,
    "57P01" => AdminShutdown,
    "57P02" => CrashShutdown,
    "57P03" => CannotConnectNow,
    "57P04" => DatabaseDropped,
    "57P05" => IdleSessionTimeout,
    "58" => SystemError,
    "58000" => SystemError,
    "58030" => IoError,
    "58P01" => UndefinedFile,
    "58P02" => DuplicateFile,
    "58P03" => FileNameTooLong,
    "F0" => ConfigFileError,
    "F0000" => ConfigFileError,
    "F0001" => LockFileExists,
    "HV" => FdwError,
    "HV000" => FdwError,
    "HV005" => FdwColumnNameNotFound,
    "HV002" => FdwDynamicParameterValueNeeded,
    "HV010" => FdwFunctionSequenceError,
    "HV021" => FdwInconsistentDescriptorInformation,
    "HV024" => FdwInvalidAttributeValue,
    "HV007" => FdwInvalidColumnName,
    "HV008" => FdwInvalidColumnNumber,
    "HV004" => FdwInvalidDataType,
    "HV006" => FdwInvalidDataTypeDescriptors,
    "HV091" => FdwInvalidDescriptorFieldIdentifier,
    "HV00B" => FdwInvalidHandle,
    "HV00C" => FdwInvalidOptionIndex,
    "HV00D" => FdwInvalidOptionName,
    "HV090" => FdwInvalidStringLengthOrBufferLength,
    "HV00A" => FdwInvalidStringFormat,
    "HV009" => FdwInvalidUseOfNullPointer,
    "HV014" => FdwTooManyHandles,
    "HV001" => FdwOutOfMemory,
    "HV00P" => FdwNoSchemas,
    "HV00J" => FdwOptionNameNotFound,
    "HV00K" => FdwReplyHandle,
    "HV00Q" => FdwSchemaNotFound,
    "HV00R" => FdwTableNotFound,
    "HV00L" => FdwUnableToCreateExecution,
    "HV00M" => FdwUnableToCreateReply,
    "HV00N" => FdwUnableToEstablishConnection,
    "P0" => PlpgsqlError,
    "P0000" => PlpgsqlError,
    "P0001" => RaiseException,
    "P0002" => NoDataFound,
    "P0003" => TooManyRows,
    "P0004" => AssertFailure,
    "XX" => InternalError,
    "XX000" => InternalError,
    "XX001" => DataCorrupted,
    "XX002" => IndexCorrupted,
  }

  # nil (no SQLSTATE) is an error of the client or the connection.
  def self.error_class(sqlstate)
    return UnableToSend if sqlstate.nil?
    ERROR_CLASSES[sqlstate] || ERROR_CLASSES[sqlstate[0, 2]] || ServerError
  end
end
