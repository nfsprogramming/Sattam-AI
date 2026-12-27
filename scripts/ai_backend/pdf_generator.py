import logging
import os
from xml.sax.saxutils import escape as xml_escape

from dotenv import load_dotenv
from openai import OpenAI
from reportlab.lib.enums import TA_CENTER, TA_JUSTIFY
from reportlab.lib.pagesizes import letter
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer

load_dotenv()
logger = logging.getLogger("sattam_pdf")
API_KEY = os.getenv("NVIDIA_API_KEY")

nim_client = None
if API_KEY:
    nim_client = OpenAI(
        base_url="https://integrate.api.nvidia.com/v1",
        api_key=API_KEY,
        timeout=120.0,
    )


def draft_appeal_text(name: str, address: str, against: str, description: str) -> str:
    if not nim_client:
        raise RuntimeError("NVIDIA_API_KEY is not configured.")

    with open(os.path.join(os.path.dirname(__file__), "prompts", "document.txt"), encoding="utf-8") as f:
        system_msg = f.read()
    user_msg = (
        f"Client Name: {name}\n"
        f"Client Address: {address}\n"
        f"Opposing Party: {against}\n"
        f"Issue Description: {description}"
    )

    response = nim_client.chat.completions.create(
        model=os.getenv("PRIMARY_MODEL", "nvidia/nemotron-3.5-super-vl-120b-a12b"),
        messages=[
            {"role": "system", "content": system_msg},
            {"role": "user", "content": user_msg},
        ],
        max_tokens=2000,
        temperature=0.3,
        extra_body={"chat_template_kwargs": {"enable_thinking": False}},
    )
    return response.choices[0].message.content.strip()


def create_pdf(name: str, address: str, against: str, description: str, output_path: str):
    text = draft_appeal_text(name, address, against, description)

    doc = SimpleDocTemplate(
        output_path,
        pagesize=letter,
        rightMargin=72,
        leftMargin=72,
        topMargin=72,
        bottomMargin=72,
    )

    styles = getSampleStyleSheet()
    styles.add(
        ParagraphStyle(
            name="Justify",
            alignment=TA_JUSTIFY,
            fontName="Times-Roman",
            fontSize=12,
            leading=18,
        )
    )
    styles.add(
        ParagraphStyle(
            name="TitleStyle",
            alignment=TA_CENTER,
            fontName="Times-Bold",
            fontSize=14,
            leading=20,
        )
    )

    story = [
        Paragraph("<b>LEGAL REPRESENTATION / COMPLAINT</b>", styles["TitleStyle"]),
        Spacer(1, 24),
    ]

    for line in text.split("\n"):
        line = line.strip()
        if line:
            story.append(Paragraph(xml_escape(line), styles["Justify"]))
            story.append(Spacer(1, 12))

    doc.build(story)
