"""Run from the project root with numpy, tflite, flatbuffers and ai-edge-litert."""
import json, re, flatbuffers, tflite as t, numpy as np
from ai_edge_litert.interpreter import Interpreter
# Small author-written training corpus. Each sentence is one example.
data = {
'Computer Science': 'Machine learning trains neural networks on data. Computer vision algorithms recognize images using deep learning. Software engineering uses algorithms and programming languages. Database systems manage data and network security. Artificial intelligence models classify text with neural networks. Cloud computing supports distributed computer systems.',
'Medicine':'Clinical trials evaluate drug treatment for patients. Medical research studies cancer and disease prevention. Patient health depends on diagnosis and therapy. Hospital patients receive treatment for heart disease. Clinical medicine studies symptoms and infection. Blood pressure predicts cardiovascular risk.',
'Physics':'Quantum mechanics explains particle energy and motion. Physics studies light waves and magnetic fields. Electron interactions change atomic energy levels. Gravity and force affect mass and velocity. Quantum particles exhibit wave properties. Electric fields influence charged particles.',
'Economics':'Economic growth depends on trade and investment. Inflation affects market prices and interest rates. Financial markets influence banking and investment. Economics studies supply demand and income. Monetary policy affects employment and inflation. International trade influences economic development.',
'Biology':'Cell division requires DNA replication. Biology studies species and evolution. Gene expression regulates protein production. Plants and animals form ecosystems. Genetic variation influences natural selection. Molecular biology examines cells and proteins.',
'Mathematics':'Algebra studies equations and polynomials. Mathematical proof uses logic and induction. Calculus studies derivatives and integrals. Linear algebra uses matrices and vectors. Probability theory examines random variables. Geometry studies angles and triangles.'}
def tokens(s): return set(re.findall('[a-z]+',s.lower()))-set('and the on in for of with and using uses studies'.split())
v=sorted(set.union(*(tokens(x) for x in data.values())))
def features(x): return np.array([int(w in tokens(x)) for w in v],np.int8)
# Nearest-centroid linear scores on binary word vectors.
w=np.stack([sum(features(s) for s in x.split('.') if s) for x in data.values()])
w=np.rint(100.0*w/np.linalg.norm(w,axis=1,keepdims=True)).astype(np.int8)
b=flatbuffers.Builder(4096)
def obj(name,**fields):
    getattr(t,name+'Start')(b)
    for k,val in fields.items(): getattr(t,name+'Add'+k)(b,val)
    return getattr(t,name+'End')(b)
def ints(*xs): return b.CreateNumpyVector(np.array(xs,np.int32))
def vec(*xs):
    b.StartVector(4,len(xs),4)
    for x in reversed(xs): b.PrependUOffsetTRelative(x)
    return b.EndVector()
def tensor(name,shape,idx,scale):
    q=obj('QuantizationParameters',Scale=b.CreateNumpyVector(np.array([scale],np.float32)),ZeroPoint=b.CreateNumpyVector(np.array([0],np.int64)))
    return obj('Tensor',Name=b.CreateString(name),Shape=ints(*shape),Type=t.TensorType.INT8,Buffer=idx,Quantization=q)
ts=vec(tensor('words',[1,len(v)],0,1),tensor('centroids',w.shape,1,.01),tensor('scores',[1,len(data)],0,.04))
op=obj('Operator',Inputs=ints(0,1,-1),Outputs=ints(2),BuiltinOptionsType=t.BuiltinOptions.FullyConnectedOptions,BuiltinOptions=obj('FullyConnectedOptions'))
sg=obj('SubGraph',Tensors=ts,Inputs=ints(0),Outputs=ints(2),Operators=vec(op),Name=b.CreateString('classifier'))
code=obj('OperatorCode',BuiltinCode=9,DeprecatedBuiltinCode=9,Version=4)
m=obj('Model',Version=3,OperatorCodes=vec(code),Subgraphs=vec(sg),Buffers=vec(obj('Buffer'),obj('Buffer',Data=b.CreateByteVector(w.tobytes()))))
b.Finish(m,b'TFL3')
open('assets/topics.tflite','wb').write(b.Output())
json.dump(dict(words=v,labels=list(data)),open('assets/topics.json','w'))
i=Interpreter(model_path='assets/topics.tflite')
i.allocate_tensors()
for k,x in enumerate(['deep neural learning','clinical health patients','quantum energy','trade markets','dna cell','algebra proof','unseen']):
    i.set_tensor(0,features(x)[None,:])
    i.invoke()
    y=i.get_tensor(2)[0]
    print(x,y)
    assert (y.argmax()==k and y.max()>0) if k<6 else not y.any()
