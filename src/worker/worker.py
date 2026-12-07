import os
import json
import boto3
import logging
import re
import uuid
from datetime import datetime, timedelta

from aws_xray_sdk.core import xray_recorder, patch_all
# Enable AWS X-Ray instrumentation
patch_all()
# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

REQUIRED_TASK_FIELDS = {
    "task_id",
    "user_sub",
    "title",
    "created_at",
}

SAFE_TEXT = re.compile(r"[A-Za-z0-9 .,_:()!?#-]+")



class Worker:
    def __init__(self):
        self.region = os.getenv("AWS_REGION", "us-east-1")
        self.queue_name = os.getenv("QUEUE_NAME", "depi-dev-tasks-queue")
        self.table_name = os.getenv("DYNAMODB_TABLE", "depi-dev-tasks-table")

        self.max_batch_size = int(os.getenv("MAX_BATCH_SIZE", "10"))
        self.poll_wait_seconds = int(os.getenv("POLL_WAIT_SECOND", "20"))

        if not 1 <= self.max_batch_size <= 10:
            raise ValueError("MAX_BATCH_SIZE must be between 1 and 10")

        if not 0 <= self.poll_wait_seconds <= 20:
            raise ValueError("POLL_WAIT_SECOND must be between 0 and 20")

        self.sqs = boto3.client("sqs", region_name=self.region)
        self.dynamodb = boto3.resource("dynamodb", region_name=self.region)
        self.table = self.dynamodb.Table(self.table_name)

    def validate_task(self, task):
        if not isinstance(task, dict):
            raise ValueError("Task must be a JSON object")

        if set(task.keys()) != REQUIRED_TASK_FIELDS:
            raise ValueError("Task must contain exactly the required fields")

        # Validate UUID fields
        for field in ("task_id", "user_sub"):
            value = task[field]

            if not isinstance(value, str):
                raise ValueError(f"{field} must be a string")

            try:
                parsed = uuid.UUID(value)
            except (ValueError, AttributeError, TypeError):
                raise ValueError(f"{field} must be a valid UUID") from None

            if str(parsed) != value.lower():
                raise ValueError(f"{field} must be a valid UUID")

        # Validate title
        title = task["title"]

        if not isinstance(title, str):
            raise ValueError("title must be a string")

        if not title or title != title.strip():
            raise ValueError("title is required and must be trimmed")

        if len(title) > 100:
            raise ValueError("title is too long")

        if not SAFE_TEXT.fullmatch(title):
            raise ValueError("title contains characters that are not allowed")

        # Validate created_at
        created_at = task["created_at"]

        if not isinstance(created_at, str):
            raise ValueError("created_at must be a string")

        try:
            date_value = created_at
            if date_value.endswith("Z"):
                date_value = date_value[:-1] + "+00:00"

            parsed_date = datetime.fromisoformat(date_value)
        except ValueError:
            raise ValueError("created_at must be valid ISO 8601") from None

        if (
            parsed_date.tzinfo is None
            or parsed_date.utcoffset() != timedelta(0)
        ):
            raise ValueError("created_at must use UTC timezone")

        return True

    def get_queue_url(self):
        response = self.sqs.get_queue_url(
            QueueName=self.queue_name
        )

        return response["QueueUrl"]
    
    def receive_messages(self):
        queue_url = self.get_queue_url()

        response = self.sqs.receive_message(
            QueueUrl=queue_url,
            MaxNumberOfMessages=self.max_batch_size,
            WaitTimeSeconds=self.poll_wait_seconds,
            AttributeNames=["ApproximateReceiveCount"]
        )

        return response.get("Messages", [])

    def get_receive_count(self, message):
        attributes = message.get("Attributes", {})
        receive_count = attributes.get("ApproximateReceiveCount", "1")

        return int(receive_count)

    def delete_message(self, message):
        queue_url = self.get_queue_url()

        self.sqs.delete_message(
            QueueUrl=queue_url,
            ReceiptHandle=message["ReceiptHandle"]
        )

        logger.info("Message deleted from SQS")

    def parse_message(self, message):
        try:
            task = json.loads(message["Body"])
            self.validate_task(task)
            return task

        except (json.JSONDecodeError, KeyError, ValueError) as error:
            logger.error(f"Invalid message: {error}")
            raise

    def update_task_status(self, task_id, status):
        self.table.update_item(
            Key={
                "task_id": task_id
            },
            UpdateExpression="SET #status = :status",
            ExpressionAttributeNames={
                "#status": "status"
            },
            ExpressionAttributeValues={
                ":status": status
            },
            ConditionExpression="attribute_exists(task_id)"
        )

    
    def start_task(self, task_id):
        self.update_task_status(task_id, "PROCESSING")
        logger.info(f"Task {task_id} is now PROCESSING")

    def complete_task(self, task_id):
        self.update_task_status(task_id, "COMPLETED")
        logger.info(f"Task {task_id} completed successfully")

    def fail_task(self, task_id, error):
        self.update_task_status(task_id, "FAILED")
        logger.error(f"Task {task_id} failed: {error}")

    def process_task(self, task):
        """
        Process a validated task.

        The actual business operation has not been implemented yet.
        Fail safely instead of marking an unprocessed task as completed.
        """
        logger.error(
            "Task processing is not implemented. Task %s cannot be completed.",
            task["task_id"]
        )
        raise NotImplementedError(
            "The actual task processing operation is not implemented yet."
        )

    def process_message(self, message):
        receive_count = self.get_receive_count(message)
        task = None
        task_completed = False

        with xray_recorder.in_segment("process_sqs_message"):
            with xray_recorder.in_subsegment("message_processing") as subsegment:
                try:
                    task = self.parse_message(message)

                    subsegment.put_annotation("task_id", task["task_id"])
                    subsegment.put_annotation("receive_count", receive_count)

                    self.start_task(task["task_id"])
                    if not self.process_task(task):
                        raise RuntimeError("Task processing returned False")
                    self.complete_task(task["task_id"])
                    task_completed = True

                    self.delete_message(message)

                except Exception as error:
                    subsegment.put_annotation("error", True)

                    if task is not None and receive_count >= 3 and not task_completed:
                        try:
                            self.fail_task(task["task_id"], error)
                        except Exception as status_error:
                            logger.error(
                                f"Could not update task status: {status_error}"
                            )

                    logger.error(
                        f"Message processing failed. Attempt {receive_count}/3: {error}"
                    )
                    raise

    def run(self):
        logger.info("Worker started")

        while True:
            messages = self.receive_messages()

            if not messages:
                logger.info("No messages received")
                continue

            for message in messages:
                try:
                    self.process_message(message)
                except Exception as error:
                    logger.error(f"Failed to process message: {error}")