"""Demo-Webshop (Platzhalter, bis die Anwendungsentwickler ihre App liefern)."""
import os

import pymysql
from flask import Flask, render_template

app = Flask(__name__)


def db():
    return pymysql.connect(unix_socket="/run/mysqld/mysqld.sock", user="webshop",
                           password=os.environ.get("DB_PASSWORD", ""), database="webshop")


@app.route("/")
def index():
    with db() as con, con.cursor() as cur:
        cur.execute("SELECT name, preis FROM produkte ORDER BY name")
        produkte = cur.fetchall()
    return render_template("index.html", produkte=produkte)


@app.route("/health")
def health():
    return "OK"
