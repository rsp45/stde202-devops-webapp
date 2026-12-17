"""Flask application factory for the STDE202 deployment."""

import configparser
import logging
import os
from logging.handlers import RotatingFileHandler
from pathlib import Path

from dotenv import load_dotenv
from flask import Flask, jsonify


def _required_env(name: str) -> str:
    value = os.environ.get(name)
    if not value:
        raise RuntimeError(f"Required environment setting {name} is missing")
    return value


def create_app() -> Flask:
    load_dotenv(_required_env("APP_ENV_FILE"), override=False)

    config_path = Path(_required_env("APP_CONFIG_FILE"))
    parser = configparser.ConfigParser()
    if not parser.read(config_path):
        raise RuntimeError(f"Unable to read application config: {config_path}")

    settings = parser["webapp"]
    app = Flask(__name__)
    app.config.update(
        APP_NAME=settings["name"],
        APP_VERSION=settings["version"],
        APP_ENV=_required_env("APP_ENV"),
    )

    log_path = Path(_required_env("APP_LOG_PATH"))
    log_path.parent.mkdir(parents=True, exist_ok=True)
    handler = RotatingFileHandler(
        log_path,
        maxBytes=settings.getint("log_max_bytes"),
        backupCount=settings.getint("log_backup_count"),
    )
    handler.setFormatter(
        logging.Formatter("%(asctime)s %(levelname)s %(name)s %(message)s")
    )
    app.logger.addHandler(handler)
    app.logger.setLevel(settings.get("log_level").upper())

    @app.get("/")
    def index():
        return jsonify(
            app=app.config["APP_NAME"],
            version=app.config["APP_VERSION"],
            environment=app.config["APP_ENV"],
            message="Application is running",
        )

    @app.get("/health")
    def health():
        return jsonify(status="ok", app=app.config["APP_NAME"]), 200

    @app.after_request
    def security_headers(response):
        response.headers.setdefault("X-Content-Type-Options", "nosniff")
        response.headers.setdefault("X-Frame-Options", "DENY")
        response.headers.setdefault("Referrer-Policy", "no-referrer")
        return response

    return app
