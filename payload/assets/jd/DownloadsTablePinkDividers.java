package org.jdownloader.gui.views.downloads.table;
import java.awt.*;
import javax.swing.*;
import javax.swing.table.*;
public final class DownloadsTablePinkDividers {
 public static void paint(JTable table, Graphics graphics){
  Graphics g=graphics.create();
  try{
   g.setColor(new Color(0x500016));
   TableColumnModel columns=table.getColumnModel();
   int x=0;
   for(int i=0;i<columns.getColumnCount()-1;i++){
    x+=columns.getColumn(i).getWidth();
    g.drawLine(x-1,0,x-1,table.getHeight()-1);
   }
  }finally{g.dispose();}
 }
}
