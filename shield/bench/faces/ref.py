import numpy as np, mediapipe as mp
from mediapipe.tasks import python as t; from mediapipe.tasks.python import vision as v
from skimage import data
o=v.FaceLandmarkerOptions(base_options=t.BaseOptions(model_asset_path='fl.task'),min_face_detection_confidence=.3,min_face_presence_confidence=.3)
m=v.FaceLandmarker.create_from_options(o); A=data.astronaut()
r=m.detect(mp.Image(image_format=mp.ImageFormat.SRGB,data=A.copy())).face_landmarks[0]
P=np.array([[p.x*512,p.y*512,p.z*512] for p in r]); print(P[[33,263,133,362,468,473]].round(2)); np.save('ref.npy',P)
