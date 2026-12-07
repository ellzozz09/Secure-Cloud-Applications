import unittest
import uuid
from datetime import datetime, timezone
from unittest.mock import patch, MagicMock

from src.worker.worker import Worker

VALID_TASK = {
    "task_id": str(uuid.uuid4()),
    "user_sub": str(uuid.uuid4()),
    "title": "Test task",
    "created_at": datetime.now(timezone.utc).isoformat(
        timespec="milliseconds"
    ),
}

class TestWorker(unittest.TestCase):

    @patch("src.worker.worker.boto3.resource")
    @patch("src.worker.worker.boto3.client")
    def setUp(self, mock_client, mock_resource):
        self.worker = Worker()

    def test_validate_task_success(self):
        task = VALID_TASK.copy()
        self.assertTrue(self.worker.validate_task(task))

    def test_validate_task_missing_field(self):
        task = VALID_TASK.copy()
        del task["user_sub"]
        with self.assertRaises(ValueError):
            self.worker.validate_task(task)

    def test_validate_task_invalid_task_id(self):
        task = VALID_TASK.copy()
        task["task_id"] = "123"
        with self.assertRaises(ValueError):
            self.worker.validate_task(task)

    def test_validate_task_invalid_user_sub(self):
        task = VALID_TASK.copy()
        task["user_sub"] = "invalid-uuid"
        with self.assertRaises(ValueError):
            self.worker.validate_task(task)

    def test_validate_task_invalid_title(self):
        task = VALID_TASK.copy()
        task["title"] = "Invalid <title>"
        with self.assertRaises(ValueError):
            self.worker.validate_task(task)

    def test_validate_task_empty_title(self):
        task = VALID_TASK.copy()
        task["title"] = "   "
        with self.assertRaises(ValueError):
            self.worker.validate_task(task)

    def test_validate_task_title_too_long(self):
        task = VALID_TASK.copy()
        task["title"] = "A" * 101
        with self.assertRaises(ValueError):
            self.worker.validate_task(task)

    def test_validate_task_rejects_extra_fields(self):
        task = VALID_TASK.copy()
        task["unexpected"] = "value"
        with self.assertRaises(ValueError):
            self.worker.validate_task(task)

    def test_validate_task_invalid_created_at(self):
        task = VALID_TASK.copy()
        task["created_at"] = "not-a-date"
        with self.assertRaises(ValueError):
            self.worker.validate_task(task)

    def test_validate_task_rejects_non_utc_datetime(self):
        task = VALID_TASK.copy()
        task["created_at"] = "2026-12-05T10:00:00+02:00"
        with self.assertRaises(ValueError):
            self.worker.validate_task(task)

    def test_validate_task_rejects_non_object(self):
        with self.assertRaises(ValueError):
            self.worker.validate_task(["task1", "task2"])

    def test_get_receive_count(self):
        message = {
            "Attributes": {
                "ApproximateReceiveCount": "2"
            }
        }

        result = self.worker.get_receive_count(message)

        self.assertEqual(result, 2)
    def test_get_receive_count_defaults_to_one(self):
        message = {}

        result = self.worker.get_receive_count(message)

        self.assertEqual(result, 1)
    def test_get_receive_count_rejects_invalid_value(self):
        message = {
            "Attributes": {
                "ApproximateReceiveCount": "invalid"
            }
        }

        with self.assertRaises(ValueError):
            self.worker.get_receive_count(message)
    def test_invalid_json_message_not_deleted(self):
        message = {
            "Attributes": {
                "ApproximateReceiveCount": "1"
            },
            "Body": '{"task_id": '
        }

        self.worker.delete_message = MagicMock()
        self.worker.fail_task = MagicMock()

        with self.assertRaises(ValueError):
            self.worker.process_message(message)

        self.worker.delete_message.assert_not_called()
        self.worker.fail_task.assert_not_called()

    @patch.dict("os.environ", {"MAX_BATCH_SIZE": "11"})
    def test_invalid_max_batch_size(self):
        with self.assertRaises(ValueError):
            Worker()

    @patch.dict("os.environ", {"POLL_WAIT_SECOND": "21"})
    def test_invalid_poll_wait_seconds(self):
        with self.assertRaises(ValueError):
            Worker()

    @patch.dict("os.environ", {"MAX_BATCH_SIZE": "5", "POLL_WAIT_SECOND": "10"})
    @patch("src.worker.worker.boto3.resource")
    @patch("src.worker.worker.boto3.client")
    def test_valid_worker_settings(self, mock_client, mock_resource):
        worker = Worker()

        self.assertEqual(worker.max_batch_size, 5)
        self.assertEqual(worker.poll_wait_seconds, 10)

    def test_message_not_deleted_when_processing_fails(self):
            message = {
                "Attributes": {
                    "ApproximateReceiveCount": "1"
                },
                "Body": '{"task_id": "123"}'
            }

            self.worker.parse_message = MagicMock(
                return_value={"task_id": "123"}
            )

            self.worker.process_task = MagicMock(
                side_effect=RuntimeError("Processing failed")
            )

            self.worker.delete_message = MagicMock()
            self.worker.fail_task = MagicMock()

            with self.assertRaises(RuntimeError):
                self.worker.process_message(message)

            self.worker.delete_message.assert_not_called()
            self.worker.fail_task.assert_not_called()
    def test_task_not_failed_before_third_attempt(self):
        message = {
            "Attributes": {
                "ApproximateReceiveCount": "2"
            },
            "Body": '{"task_id": "123"}'
        }

        self.worker.parse_message = MagicMock(
            return_value={"task_id": "123"}
        )

        self.worker.process_task = MagicMock(
            side_effect=RuntimeError("Processing failed")
        )

        self.worker.fail_task = MagicMock()

        with self.assertRaises(RuntimeError):
            self.worker.process_message(message)

        self.worker.fail_task.assert_not_called()
    def test_task_failed_on_third_attempt(self):
        message = {
            "Attributes": {
                "ApproximateReceiveCount": "3"
            },
            "Body": '{"task_id": "123"}'
        }

        self.worker.parse_message = MagicMock(
            return_value={"task_id": "123"}
        )

        self.worker.process_task = MagicMock(
            side_effect=RuntimeError("Processing failed")
        )

        self.worker.fail_task = MagicMock()
        self.worker.delete_message = MagicMock()

        with self.assertRaises(RuntimeError):
            self.worker.process_message(message)

        self.worker.fail_task.assert_called_once()
        self.worker.delete_message.assert_not_called()

    @patch("src.worker.worker.xray_recorder.in_subsegment")
    @patch("src.worker.worker.xray_recorder.in_segment")
    def test_process_message_creates_segment(
        self, mock_segment, mock_subsegment
    ):
        mock_segment.return_value.__enter__ = MagicMock()
        mock_segment.return_value.__exit__ = MagicMock(return_value=False)

        mock_subsegment.return_value.__enter__ = MagicMock()
        mock_subsegment.return_value.__exit__ = MagicMock(return_value=False)

        message = {
            "Attributes": {
                "ApproximateReceiveCount": "1"
            },
            "Body": '{"task_id": "123"}'
        }

        self.worker.parse_message = MagicMock(
            return_value={"task_id": "123"}
        )
        self.worker.process_task = MagicMock(return_value=True)
        self.worker.start_task = MagicMock()
        self.worker.complete_task = MagicMock()
        self.worker.delete_message = MagicMock()

        self.worker.process_message(message)

        mock_segment.assert_called_once_with("process_sqs_message")
        mock_subsegment.assert_called_once_with("message_processing")
        mock_segment.return_value.__exit__.assert_called_once()
        mock_subsegment.return_value.__exit__.assert_called_once()
    def test_successful_task_lifecycle(self):
        message = {
            "Attributes": {
                "ApproximateReceiveCount": "1"
            },
            "Body": '{"task_id": "123"}'
        }

        self.worker.parse_message = MagicMock(
            return_value={"task_id": "123"}
        )

        self.worker.start_task = MagicMock()
        self.worker.process_task = MagicMock(return_value=True)
        self.worker.complete_task = MagicMock()
        self.worker.delete_message = MagicMock()

        self.worker.process_message(message)

        self.worker.start_task.assert_called_once_with("123")
        self.worker.process_task.assert_called_once_with(
            {"task_id": "123"}
        )
        self.worker.complete_task.assert_called_once_with("123")
        self.worker.delete_message.assert_called_once_with(message)


    def test_task_not_completed_when_processing_returns_false(self):
        message = {
            "Attributes": {
                "ApproximateReceiveCount": "1"
            },
            "Body": '{"task_id": "123"}'
        }

        self.worker.parse_message = MagicMock(
            return_value={"task_id": "123"}
        )
        self.worker.start_task = MagicMock()
        self.worker.process_task = MagicMock(return_value=False)
        self.worker.complete_task = MagicMock()
        self.worker.delete_message = MagicMock()

        with self.assertRaises(RuntimeError):
            self.worker.process_message(message)

        self.worker.complete_task.assert_not_called()
        self.worker.delete_message.assert_not_called()


    def test_message_not_deleted_when_delete_fails(self):
        message = {
            "Attributes": {
                "ApproximateReceiveCount": "1"
            },
            "Body": '{"task_id": "123"}'
        }

        self.worker.parse_message = MagicMock(
            return_value={"task_id": "123"}
        )

        self.worker.start_task = MagicMock()
        self.worker.process_task = MagicMock(return_value=True)
        self.worker.complete_task = MagicMock()

        self.worker.delete_message = MagicMock(
            side_effect=RuntimeError("SQS delete failed")
        )

        self.worker.fail_task = MagicMock()

        with self.assertRaises(RuntimeError):
            self.worker.process_message(message)

        self.worker.complete_task.assert_called_once_with("123")
        self.worker.delete_message.assert_called_once_with(message)
        self.worker.fail_task.assert_not_called()

    def test_task_not_marked_failed_when_delete_fails_after_completion(self):
        message = {
            "Attributes": {
                "ApproximateReceiveCount": "3"
            },
            "Body": '{"task_id": "123"}'
        }

        self.worker.parse_message = MagicMock(
            return_value={"task_id": "123"}
        )
        self.worker.start_task = MagicMock()
        self.worker.process_task = MagicMock(return_value=True)
        self.worker.complete_task = MagicMock()
        self.worker.delete_message = MagicMock(
            side_effect=RuntimeError("SQS delete failed")
        )
        self.worker.fail_task = MagicMock()

        with self.assertRaises(RuntimeError):
            self.worker.process_message(message)

        self.worker.complete_task.assert_called_once_with("123")
        self.worker.delete_message.assert_called_once_with(message)
        self.worker.fail_task.assert_not_called()

    def test_task_not_processed_when_start_fails(self):
        message = {
            "Attributes": {
                "ApproximateReceiveCount": "1"
            },
            "Body": '{"task_id": "123"}'
        }

        self.worker.parse_message = MagicMock(
            return_value={"task_id": "123"}
        )

        self.worker.start_task = MagicMock(
            side_effect=RuntimeError("DynamoDB update failed")
        )

        self.worker.process_task = MagicMock(return_value=True)
        self.worker.delete_message = MagicMock()

        with self.assertRaises(RuntimeError):
            self.worker.process_message(message)

        self.worker.process_task.assert_not_called()
        self.worker.delete_message.assert_not_called()


    def test_real_payload_fails_safely_without_completing_or_deleting(self):
        import json

        task = {
            "task_id": str(uuid.uuid4()),
            "user_sub": str(uuid.uuid4()),
            "title": "Real worker lifecycle test",
            "created_at": datetime.now(timezone.utc).isoformat(
                timespec="milliseconds"
            ),
        }
        message = {
            "Attributes": {"ApproximateReceiveCount": "1"},
            "Body": json.dumps(task),
        }

        self.worker.start_task = MagicMock()
        self.worker.complete_task = MagicMock()
        self.worker.delete_message = MagicMock()

        with self.assertRaises(NotImplementedError):
            self.worker.process_message(message)

        self.worker.start_task.assert_called_once_with(task["task_id"])
        self.worker.complete_task.assert_not_called()
        self.worker.delete_message.assert_not_called()

    def test_unimplemented_process_task_fails_safely(self):
        task = VALID_TASK.copy()

        with self.assertRaises(NotImplementedError):
            self.worker.process_task(task)


    def test_update_task_status(self):
        self.worker.table.update_item = MagicMock()
        self.worker.update_task_status("123", "PROCESSING")

        self.worker.table.update_item.assert_called_once_with(
            Key={"task_id": "123"},
            UpdateExpression="SET #status = :status",
            ExpressionAttributeNames={
                "#status": "status"
            },
            ExpressionAttributeValues={
                ":status": "PROCESSING"
            },
            ConditionExpression="attribute_exists(task_id)"
        )
    def test_update_task_status_propagates_dynamodb_error(self):
        self.worker.table.update_item = MagicMock(
            side_effect=RuntimeError("DynamoDB unavailable")
        )

        with self.assertRaisesRegex(
            RuntimeError,
            "DynamoDB unavailable"
        ):
            self.worker.update_task_status("123", "PROCESSING")
    def test_task_status_transitions(self):
        self.worker.update_task_status = MagicMock()

        self.worker.start_task("123")
        self.worker.complete_task("123")
        self.worker.fail_task("123", "Processing error")

        self.assertEqual(
            self.worker.update_task_status.call_args_list,
            [
                unittest.mock.call("123", "PROCESSING"),
                unittest.mock.call("123", "COMPLETED"),
                unittest.mock.call("123", "FAILED")
            ]
        )

if __name__ == "__main__":
    unittest.main()

