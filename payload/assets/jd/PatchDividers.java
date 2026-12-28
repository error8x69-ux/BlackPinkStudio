import java.nio.file.*;
import java.util.zip.*;
import org.objectweb.asm.*;

public class PatchDividers implements Opcodes {
 static final String TABLE="org/jdownloader/gui/views/downloads/table/DownloadsTable";
 static final String PANEL="org/jdownloader/gui/views/downloads/DownloadsPanel";
 static void color(MethodVisitor m){
  m.visitTypeInsn(NEW,"java/awt/Color");m.visitInsn(DUP);m.visitLdcInsn(0x500016);
  m.visitMethodInsn(INVOKESPECIAL,"java/awt/Color","<init>","(I)V",false);
 }
 public static void main(String[] args)throws Exception {
  int patched=0;
  try(ZipInputStream in=new ZipInputStream(Files.newInputStream(Path.of(args[0])));
      ZipOutputStream out=new ZipOutputStream(Files.newOutputStream(Path.of(args[1])))){
   ZipEntry e;
   while((e=in.getNextEntry())!=null){
    byte[] data=in.readAllBytes();
    String owner=e.getName().replaceFirst("\\.class$","");
    if(owner.equals(TABLE)||owner.equals(PANEL)){
     ClassReader reader=new ClassReader(data);ClassWriter writer=new ClassWriter(reader,ClassWriter.COMPUTE_MAXS);
     reader.accept(new ClassVisitor(ASM9,writer){
      public void visitEnd(){
       if(owner.equals(TABLE)){
        MethodVisitor m=super.visitMethod(ACC_PUBLIC,"paintComponent","(Ljava/awt/Graphics;)V",null,null);
        m.visitCode();m.visitVarInsn(ALOAD,0);m.visitVarInsn(ALOAD,1);
        m.visitMethodInsn(INVOKESPECIAL,"org/jdownloader/gui/views/components/packagetable/PackageControllerTable","paintComponent","(Ljava/awt/Graphics;)V",false);
        m.visitVarInsn(ALOAD,0);m.visitVarInsn(ALOAD,1);
        m.visitMethodInsn(INVOKESTATIC,TABLE+"PinkDividers","paint","(Ljavax/swing/JTable;Ljava/awt/Graphics;)V",false);
        m.visitInsn(RETURN);m.visitMaxs(2,2);m.visitEnd();
       }
       super.visitEnd();
      }
      public MethodVisitor visitMethod(int a,String n,String d,String s,String[] ex){
       MethodVisitor base=super.visitMethod(a,n,d,s,ex);
       if(!n.equals("<init>"))return base;
       return new MethodVisitor(ASM9,base){
        public void visitInsn(int op){
         if(op==RETURN){
          if(owner.equals(TABLE)){
           super.visitVarInsn(ALOAD,0);super.visitInsn(ICONST_0);
           super.visitMethodInsn(INVOKEVIRTUAL,TABLE,"setShowVerticalLines","(Z)V",false);
           super.visitVarInsn(ALOAD,0);super.visitInsn(ICONST_0);
           super.visitMethodInsn(INVOKEVIRTUAL,TABLE,"setShowHorizontalLines","(Z)V",false);
           super.visitVarInsn(ALOAD,0);super.visitTypeInsn(NEW,"java/awt/Dimension");super.visitInsn(DUP);
           super.visitInsn(ICONST_0);super.visitInsn(ICONST_0);
           super.visitMethodInsn(INVOKESPECIAL,"java/awt/Dimension","<init>","(II)V",false);
           super.visitMethodInsn(INVOKEVIRTUAL,TABLE,"setIntercellSpacing","(Ljava/awt/Dimension;)V",false);
          }else{
           super.visitVarInsn(ALOAD,0);super.visitFieldInsn(GETFIELD,PANEL,"tableScrollPane","Ljavax/swing/JScrollPane;");
           super.visitInsn(DUP);
           super.visitMethodInsn(INVOKEVIRTUAL,"javax/swing/JScrollPane","getBorder","()Ljavax/swing/border/Border;",false);
           super.visitInsn(ICONST_0);super.visitInsn(ICONST_0);super.visitInsn(ICONST_1);super.visitInsn(ICONST_0);color(this);
           super.visitMethodInsn(INVOKESTATIC,"javax/swing/BorderFactory","createMatteBorder","(IIIILjava/awt/Color;)Ljavax/swing/border/MatteBorder;",false);
           super.visitMethodInsn(INVOKESTATIC,"javax/swing/BorderFactory","createCompoundBorder","(Ljavax/swing/border/Border;Ljavax/swing/border/Border;)Ljavax/swing/border/CompoundBorder;",false);
           super.visitMethodInsn(INVOKEVIRTUAL,"javax/swing/JScrollPane","setBorder","(Ljavax/swing/border/Border;)V",false);
          }
         }
         super.visitInsn(op);
        }
       };
      }
     },0);
     data=writer.toByteArray();patched++;
    }
    ZipEntry n=new ZipEntry(e.getName());n.setTime(e.getTime());out.putNextEntry(n);out.write(data);out.closeEntry();
   }
   out.putNextEntry(new ZipEntry(TABLE+"PinkDividers.class"));
   out.write(Files.readAllBytes(Path.of(args[2])));out.closeEntry();
  }
  if(patched!=2)throw new IllegalStateException("Expected 2 classes; got "+patched);
  System.out.println("Added subtle #500016 column lines and bottom list divider; retained existing progress fix.");
 }
}
