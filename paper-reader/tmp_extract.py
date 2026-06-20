import fitz
import sys

pdf_path = r"f:\CASIA\Drone Swarm Situational Awareness Algorithm\AntiUAVResearchPapers\意图识别\面向无人机集群反制的意图识别方法研究综述_杨书恒.pdf"
output_path = r"C:\Users\shy\.claude\skills\paper-reader\tmp_paper_text.txt"

doc = fitz.open(pdf_path)
with open(output_path, "w", encoding="utf-8") as f:
    f.write(f"Total pages: {doc.page_count}\n\n")
    for i in range(doc.page_count):
        text = doc[i].get_text()
        f.write(f"\n=== Page {i+1} ===\n")
        f.write(text)
    f.write("\n=== DONE ===\n")
print("Done writing to", output_path)
